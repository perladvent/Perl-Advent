#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' )->realpath;

# A fake repo whose build/render steps and chown/http_this just log their args.
# The http_this stub runs $SERVE, so a test can act while the preview serves;
# the render stub fails while a file named "fail" exists.
my $fake = path( tempdir( CLEANUP => 1 ) );
# Logs go in a subdirectory, out of the watched one.
my $log  = $fake->child( 'var', 'log' )->touchpath;
$fake->child('a.pod')->touch;
$fake->child('script')->mkpath;
$root->child( 'script', 'docker-preview.sh' )->copy( $fake->child('script') );
my %stub = (
    'script/build-site.sh'      => 'exit "${BUILD_RC:-0}"',
    'script/preview-article.sh' => '[ -e fail ] && exit 1; exit "${RENDER_RC:-0}"',
    'bin/chown'                 => '',
    'bin/http_this'             => 'eval "${SERVE:-}"',
);
for my $file ( keys %stub ) {
    my $name = path($file)->basename;
    $fake->child($file)->touchpath->spew(
        qq{#!/bin/sh\necho "$name \$*" >> "$log"\n$stub{$file}\n} );
    $fake->child($file)->chmod(0755);
}

sub preview {
    my ($env) = @_;
    $log->spew('');
    local $ENV{PATH} = "$fake/bin:$ENV{PATH}";
    local @ENV{ keys %$env } = values %$env;
    my $err = $fake->child( 'var', 'stderr' );
    system 'sh', '-c', 'err=$1; shift; bash "$@" >/dev/null 2>"$err"', '_',
        $err, $fake->child( 'script', 'docker-preview.sh' );
    return ( $? >> 8, $log->slurp, $err->slurp );
}

sub renders { scalar( () = $_[0] =~ /^preview-article\.sh a\.pod$/mg ) }

my %base = ( ARTICLE => 'a.pod', HOST_UID_GID => '1:2', PORT => 9999 );

subtest 'serve' => sub {
    my ( $rc, $log ) = preview( {%base} );
    is $rc, 0, 'exits 0 when the server does';
    like $log, qr{
        ^build-site\.sh\ --single-year\ 2026\n
        preview-article\.sh\ a\.pod\n
        chown\ -R\ --\ 1:2\ out\n
        http_this\ out\ --host\ 0\.0\.0\.0\ --port\ 9999\ --autoindex$
    }mx, 'builds, renders, hands out/ back, then serves on PORT';
    is renders($log), 1, 'no re-render without a change';
};

subtest 'render fails' => sub {
    my ( $rc, $log ) = preview( { %base, RENDER_RC => 3 } );
    is $rc, 3, 'propagates the render status';
    like $log, qr{^chown -R -- 1:2 out$}m, 'still hands out/ back';
    unlike $log, qr{http_this}, 'does not serve';
};

subtest 'build fails' => sub {
    my ( $rc, $log ) = preview( { %base, BUILD_RC => 4 } );
    is $rc, 4, 'propagates the build status';
    like $log, qr{^chown -R -- 1:2 out$}m, 'still hands out/ back';
    unlike $log, qr{preview-article|http_this}, 'neither renders nor serves';
};

subtest 'missing ARTICLE' => sub {
    my ( $rc, $log, $err ) = preview( { %base, ARTICLE => 'nope.pod' } );
    is $rc, 1, 'exits 1';
    is $log, '', 'does nothing else';
    like $err, qr{no such file: nope\.pod}, 'says why';
};

subtest 'no HOST_UID_GID' => sub {
    my ( $rc, $log ) = preview( { %base, HOST_UID_GID => '' } );
    is $rc, 0, 'exits 0';
    unlike $log, qr{chown}, 'skips chown';
};

subtest 'server exit status' => sub {
    my ($rc) = preview( { %base, SERVE => 'exit 5' } );
    is $rc, 5, 'propagates it';
};

subtest 're-renders on save' => sub {
    my ( $rc, $log )
        = preview( { %base, SERVE => 'sleep 1.5; touch a.pod; sleep 2' } );
    is $rc, 0, 'exits 0';
    is renders($log), 2, 'renders again after the article changes';
    like $log, qr{^preview-article\.sh a\.pod\nchown -R -- 1:2 out\n\z}m,
        'hands out/ back after the re-render';
};

subtest 're-renders on a new image in static/' => sub {
    my ( undef, $log ) = preview(
        {   %base,
            SERVE => 'sleep 1.5; mkdir static; touch static/x.png; sleep 2',
        }
    );
    is renders($log), 2, 'renders again';
    $fake->child('static')->remove_tree;
};

subtest 'a failed re-render keeps watching' => sub {
    my ( $rc, $log, $err ) = preview(
        {   %base,
            SERVE => 'sleep 1.5; touch fail; sleep 2; rm fail; sleep 2',
        }
    );
    is $rc, 0, 'exits 0';
    is renders($log), 3, 'renders after each change';
    like $err, qr{Render failed}, 'says the re-render failed';
};

subtest 'SIGTERM' => sub {
    my ($rc) = preview(
        {   %base,
            SERVE => 'sleep 1; kill -TERM $PPID; sleep 5; echo late >> "$0.late"',
        }
    );
    is $rc, 143, 'exits as terminated';
    sleep 5;
    ok !-e "$fake/bin/http_this.late", 'stops the server';
};

done_testing;

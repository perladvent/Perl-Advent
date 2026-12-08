#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' )->realpath;

# A fake repo with a fixed deps tag and a docker stub that logs its args.
# With PULL set, `docker pull` prints it as its error and fails; with
# PULL_WARN set, it prints that and succeeds.
my $fake = path( tempdir( CLEANUP => 1 ) );
my $log  = $fake->child('log');
$fake->child('script')->mkpath;
$root->child( 'script', 'docker-image.sh' )->copy( $fake->child('script') );
my %stub = (
    'script/ci/docker-deps-tag.sh' => 'echo deps-abc',
    'bin/docker'                   => <<'SH',
echo "docker $*" >> "$LOG"
[ "$1" = pull ] || exit 0
[ -z "${PULL:-}" ] || { echo "$PULL" >&2; exit 1; }
[ -z "${PULL_WARN:-}" ] || echo "$PULL_WARN" >&2
SH
);
for my $file ( keys %stub ) {
    $fake->child($file)->touchpath->spew("#!/bin/sh\n$stub{$file}\n");
    $fake->child($file)->chmod(0755);
}

sub image {
    my ( $env, @args ) = @_;
    $log->spew('');
    local $ENV{PATH} = "$fake/bin:$ENV{PATH}";
    local $ENV{LOG}  = "$log";
    local $ENV{PERL_ADVENT_IMAGE_TAG};
    local @ENV{ keys %$env } = values %$env;
    my $err = $fake->child('stderr');
    system 'sh', '-c', 'err=$1; shift; bash "$@" >/dev/null 2>"$err"', '_',
        $err, $fake->child( 'script', 'docker-image.sh' ), @args;
    return ( $? >> 8, $log->slurp, $err->slurp );
}

my $image = 'ghcr.io/perladvent/perl-advent';

# Real daemon errors for a tag that doesn't exist, and for other failures.
my @missing = (
    qq{Error response from daemon: failed to resolve reference "$image:deps-abc": $image:deps-abc: not found},
    "Error response from daemon: manifest unknown",
);
my @other = (
    'Error response from daemon: Get "https://ghcr.io/v2/": dial tcp: lookup ghcr.io: no such host',
    'Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?',
    'Error response from daemon: denied: requested access to the resource is denied',
    'script/docker-image.sh: line 40: docker: command not found',
);

subtest 'pull' => sub {
    my ( $rc, $log ) = image( {} );
    is $rc, 0, 'exits 0';
    is $log, <<"LOG", 'pulls the amd64 image for the deps tag and tags it';
docker pull --platform linux/amd64 $image:deps-abc
docker tag $image:deps-abc perl-advent:latest
LOG
};

subtest 'pull with a warning' => sub {
    my $warn = 'WARNING: image platform does not match host';
    my ( $rc, $log, $err ) = image( { PULL_WARN => $warn } );
    is $rc, 0, 'exits 0';
    like $log, qr{^docker tag }m, 'tags the image';
    is scalar( () = $err =~ /^\Q$warn\E$/mg ), 1, 'shows the warning once';
};

subtest 'no published image' => sub {
    for my $msg (@missing) {
        my ( $rc, $log, $err ) = image( { PULL => $msg } );
        is $rc, 0, "exits 0 on: $msg";
        like $log, qr{^docker compose build perl-advent$}m, 'builds instead';
        like $err, qr{No published image $image:deps-abc}, 'says why';
    }
};

subtest '--pull-only with no published image' => sub {
    my ( $rc, $log ) = image( { PULL => $missing[0] }, '--pull-only' );
    is $rc, 1, 'exits 1';
    unlike $log, qr{build|tag}, 'neither builds nor tags';
};

subtest 'pull fails for another reason' => sub {
    for my $msg (@other) {
        my ( $rc, $log, $err ) = image( { PULL => $msg } );
        is $rc, 1, "exits 1 on: $msg";
        unlike $log, qr{build}, 'does not build';
        like $err, qr{\Q$msg\E.*could not pull}s, 'shows the error';
    }
};

subtest 'PERL_ADVENT_IMAGE_TAG' => sub {
    my ( $rc, $log ) = image( { PERL_ADVENT_IMAGE_TAG => 'latest' } );
    is $rc, 0, 'exits 0';
    like $log, qr{^docker pull --platform linux/amd64 $image:latest$}m,
        'picks the tag';

    ( $rc, $log ) = image( { PERL_ADVENT_IMAGE_TAG => 'latest' }, '--pull-only' );
    is $rc, 0, 'exits 0';
    like $log, qr{^docker pull .*:deps-abc$}m, 'is ignored by --pull-only';

    ( $rc, $log ) = image( { PERL_ADVENT_IMAGE_TAG => 'x/../y' } );
    is $rc, 2, 'rejects a non-tag';
    is $log, '', 'without calling docker';
};

subtest 'unknown argument' => sub {
    my ( $rc, $log, $err ) = image( {}, '--pul-only' );
    is $rc, 2, 'exits 2';
    like $err, qr{usage}, 'shows usage';
};

done_testing;

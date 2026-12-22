#!/usr/bin/env perl

=head1 SYNOPSIS

    perl script/check-images.pl [out]

=head1 DESCRIPTION

Lists every local C<< <img src> >> in the built site whose file is missing, as
C<page TAB src>, and exits 1 if there are any. It reads files only, so it
needs no server. External images (C<https:>, C<//host>, C<data:>) are skipped.

=cut

use v5.36;

use Mojo::DOM    ();
use Path::Tiny   qw( path );
use URI::Escape  qw( uri_unescape );

my $root = path( shift // 'out' );
die "$root is not a directory\n" unless -d $root;

my @missing;
my $pages = $root->iterator( { recurse => 1 } );
while ( my $page = $pages->() ) {
    next unless $page =~ /\.html?\z/ && -f $page;
    my $dom = Mojo::DOM->new( $page->slurp_raw );
    for my $src ( $dom->find('img[src]')->map( attr => 'src' )->each ) {
        next if $src =~ m{\A\s*\z|\A(?:[a-z][a-z0-9+.-]*:|//)}i;
        ( my $file = $src ) =~ s/[?#].*//s;
        $file = uri_unescape($file);
        my $target
            = $file =~ m{\A/}
            ? $root->child($file)
            : $page->parent->child($file);
        push @missing, join "\t", $page->relative($root), $src
            unless -f $target;
    }
}

say for sort @missing;
exit( @missing ? 1 : 0 );

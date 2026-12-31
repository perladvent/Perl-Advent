#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use Path::Tiny qw( path );

my $script = path($FindBin::Bin)->parent->child(qw( script check-images.pl ));
my $site   = Path::Tiny->tempdir( TEMPLATE => 'check-images-XXXXXX' );

$site->child('logo.png')->touch;
$site->child(qw( 2021 shot.png ))->touchpath;
$site->child(qw( 2021 page.html ))->spew(
    join "\n",
    '<img src="shot.png">',               # relative, present
    '<img src="/logo.png?v=1">',          # root-absolute, present
    '<img src="https://example.com/x.png">',
    '<img src="data:image/gif;base64,R0lGOD">',
    '<img src="01/1.png">',               # missing subdirectory file
    '<img src="../gone.gif">',            # missing, relative to the parent
);

my $got = qx{"$^X" "$script" "$site"};
is $? >> 8, 1, 'exits 1 when an image is missing';
is $got, "2021/page.html\t../gone.gif\n2021/page.html\t01/1.png\n",
    'lists only the missing local images';

$site->child(qw( 2021 01 1.png ))->touchpath;
$site->child('gone.gif')->touch;
$got = qx{"$^X" "$script" "$site"};
is $? >> 8, 0,  'exits 0 when every image resolves';
is $got,    '', 'and prints nothing';

# build-site.sh copies 2000-2010 into out/ verbatim, so check the sources
for my $year ( 2000 .. 2010 ) {
    my $dir = path($FindBin::Bin)->parent->child($year);
    $got = qx{"$^X" "$script" "$dir"};
    is $? >> 8, 0,  "$year archive: exits 0";
    is $got,    '', "$year archive: no missing images";
}

done_testing;

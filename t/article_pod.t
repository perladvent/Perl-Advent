#!/usr/bin/env perl
use v5.26;
use open qw(:std :encoding(UTF-8));
use experimental qw(signatures);

use Test::More;
use Time::Piece;

=head NAME

t/article_pod.t - check the Perl Advent articles' headers and pod

=head1 SYNOPSIS

	% prove t/article_pod.t

	% perl t/article_pod.t file1 file2 ...

=head1 DESCRIPTION

=head1 AUTHOR

brian d foy, bdfoy@cpan.org

=head1 COPYRIGHT

Copyright © 2022, brian d foy. All rights reserved.

=head1 LICENSE

Whatever the license is for https://github.com/perladvent/Perl-Advent

=cut

unless( @ARGV ) {
	# most years don't do the pod stuff the way we do it now
	# make fancier later

	my $current_year = localtime->year;
	my $y = join ',', 2011 .. $current_year;
	@ARGV = glob( "{$y}/articles/*.pod" );
	push @ARGV, glob( "{$y}/incoming/*.pod");
	}

foreach my $path ( @ARGV ) {
	my $text = read_text($path);
	my( $header, $pod ) = split_text( $text )->@*;

	subtest $path => sub {
		subtest "header for $path" => sub { check_header( $header ) };
		subtest "pod for $path"	   => sub { check_pod( $pod ) };
		subtest "pod strict for $path" => sub { check_pod_strict( $pod ) };
		subtest "iframe allow for $path" => sub { check_iframe_allow( $text ) };
		};
	}

subtest 'iframe allow= lint' => sub {
	my @cases = (
		[ '<iframe src="x" allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share">' => 1 ],
		[ '<iframe allow="autoplay">'                                            => 1 ],
		[ '<iframe allow=camera>'                                                => 1 ],
		[ '<iframe data-allow="fullscreen" allow="camera">'                      => 1 ],
		[ q{<iframe title="a>b" allow="camera">}                                 => 1 ],
		[ '<iframe allow="encrypted-media; picture-in-picture" allowfullscreen>' => 0 ],
		[ q{<iframe allow="fullscreen 'self'">}                                  => 0 ],
		[ '<iframe src="x">'                                                     => 0 ],
		);
	is( !!bad_iframes( $_->[0] ), !!$_->[1], $_->[0] ) for @cases;
	};

done_testing();


sub check_header ( $header ) {
	state @required = qw(title topic author);
	my %lines =
		map { my @a = split /:/, $_, 2; $a[0] = lc($a[0]); @a }
		split /\R/, $header;

	foreach my $field ( @required ) {
		ok( exists $lines{$field}, "Required field <$field> is there" );
		}
	}

# Mostly stolen from Test::Pod
sub check_pod ( $pod ) {
	state $rc = require Pod::Simple;
	my $checker = Pod::Simple->new;

	my $name = "Pod checks passes";

	$checker->output_string( \my $trash ); # Ignore any output

	$checker->parse_string_document( $pod );

	my $ok = !$checker->any_errata_seen;
	$name .= ' (no pod)' if !$checker->content_seen;

	ok( $ok, $name );

	if ( !$ok ) {
		my $lines = $checker->{errata};
		for my $line ( sort { $a<=>$b } keys %$lines ) {
			my $errors = $lines->{$line};
			diag( "line $line: $_" ) for @$errors;
		}
	}

	return $ok;
	}

# Strict POD validation using Pod::Checker
sub check_pod_strict ( $pod ) {
	state $rc1 = require Pod::Checker;
	state $rc2 = require IO::String;

	my $name = "Pod::Checker strict validation passes";

	# Pod::Checker needs to work with filehandles
	# Use IO::String for in-memory filehandle
	my $pod_fh = IO::String->new($pod);
	my $errors = '';
	my $err_fh = IO::String->new($errors);

	# podchecker returns -1 for no pod, 0 for valid, >0 for errors
	my $result = Pod::Checker::podchecker($pod_fh, $err_fh);

	my $ok = ($result == 0 || $result == -1);  # -1 means no pod found, which is ok for partial docs

	ok( $ok, $name );

	if ( !$ok && $errors ) {
		diag( "Pod::Checker errors:\n$errors" );
	}

	return $ok;
	}

# Embeds need only playback features; an allowlist also catches what YouTube's stock snippet adds next
sub check_iframe_allow ( $text ) {
	my @bad = bad_iframes( $text );
	ok( !@bad, "iframe allow= lists only playback features" );
	diag( "$_\nUse allow=\"encrypted-media; picture-in-picture\" plus allowfullscreen" ) for @bad;
	}

sub bad_iframes ( $text ) {
	state %playback = map { $_ => 1 } qw( encrypted-media picture-in-picture fullscreen );
	# Quote-aware tags and every whitespace-led allow=, so data-allow= or a quoted > can't hide one
	grep {
		my @allow = /\sallow\s*=\s*(?|"([^"]*)"|'([^']*)'|([^\s>]+))/gi;
		grep { !$playback{ lc( ( split ' ' )[0] ) } } grep { /\S/ } map { split /;/ } @allow;
		} $text =~ /(<iframe\b(?:[^>"']|"[^"]*"|'[^']*')*>)/gi;
	}

sub read_text ( $path ) {
	my $article_text = do { local( @ARGV, $/ ) = $path; <<>> };
	}

sub split_text ( $text ) { [ split /\R{2}/, $text, 2 ] }

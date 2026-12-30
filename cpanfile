use strict;
use warnings;

requires 'HTML::Escape';
requires 'Path::Tiny';
requires 'Text::Markdown';
requires 'URI';
requires 'XML::Writer';
requires 'WWW::AdventCalendar';
requires 'YAML::XS';

on 'test' => sub {
    requires 'IPC::Run3';
    requires 'Mojolicious';
};

on 'develop' => sub {
    requires 'App::HTTPThis';
    requires 'Getopt::Kingpin';
    requires 'Plack';
};

#!/usr/bin/perl
# Usage: perl nowplaying.pl <path to libAlbaNowPlaying.dylib> [toggle|play|pause|next|previous]
# With no command it streams now-playing JSON lines until stdin closes.
use strict;
use warnings;
use DynaLoader;

my $dylib = shift or die "usage: $0 <dylib> [command]\n";
$ENV{ALBA_NOWPLAYING_COMMAND} = shift if @ARGV;
$| = 1;

my $handle = DynaLoader::dl_load_file($dylib, 0) or die DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($handle, "alba_nowplaying") or die DynaLoader::dl_error() . "\n";
DynaLoader::dl_install_xsub("main::nowplaying", $symbol);
nowplaying();

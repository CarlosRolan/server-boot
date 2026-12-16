#!/usr/bin/perl -T
# Run on a Proxmox host, as root:  perl -T test_files.pl
# Works only inside a temporary folder.
use strict;
use warnings;
use utf8;

use FindBin;
use lib map { m/^(.*)$/ } $FindBin::Bin;
use Digest::SHA;
use Encode qw(encode);
use Fcntl;
use File::Temp;
use MIME::Base64 qw(encode_base64);
use POSIX ();
use Test::More;

BEGIN {
    $ENV{PATH} = '/usr/sbin:/usr/bin:/sbin:/bin';
    my ($file) = "$FindBin::Bin/ClaudePanelFiles.pm" =~ m/^(.*)$/;
    require $file;
    $INC{'PVE/API2/ClaudePanelFiles.pm'} = $file;
}

my $class = 'PVE::API2::ClaudePanelFiles';
my $dir = File::Temp->newdir();
my $root = "$dir";
chmod(0755, $root);

sub b64 { return encode_base64(encode('UTF-8', $_[0]), '') }

sub call {
    my ($name, %param) = @_;
    return $class->handle($class->map_method_by_name($name), { node => 'localhost', %param }, 1);
}

sub fails {
    my ($like, $text, @call) = @_;
    eval { call(@call) };
    like("$@", $like, $text);
}

sub content {
    open(my $fh, '<:raw', $_[0]) or return undef;
    local $/;
    return <$fh>;
}

for my $name (qw(list download upload mkdir)) {
    my $info = $class->map_method_by_name($name);
    ok(!$info->{permissions} && $info->{protected}, "$name is for root\@pam only");
}

# folders
call('mkdir', filepath => b64($root), name => b64('año & <b>x'));
my %entry = map { $_->{text} => $_ } call('list', filepath => b64($root))->@*;
my $sub = $entry{'año & <b>x'};
is($sub->{type}, 'd', 'folder created and listed with its special characters');
is($sub->{leaf}, 0, 'folder can be opened');
fails(qr/exists/, 'existing folder is refused', 'mkdir', filepath => b64($root), name => b64('año & <b>x'));
ok(scalar(grep { $_->{text} eq 'etc' } call('list', filepath => '/')->@*), 'lists /');

# names and paths
fails(qr/invalid name|name/, "name '$_' is refused", 'mkdir', filepath => b64($root), name => b64($_))
    for ('..', '.', 'a/b', "a\0b");
fails(qr/invalid path|filepath/, "path '$_' is refused", 'list', filepath => b64($_)) for ('etc', "/etc\0x");
fails(qr/cannot open folder/, 'missing folder', 'list', filepath => b64("$root/none"));

# upload in pieces, into the folder just created
my $id = '0' x 32;
my @up = (filepath => $sub->{filepath}, name => b64('datos ñ.bin'), id => $id);
my $one = join('', map { chr($_ % 256) } 0 .. 262143);
call('upload', @up, offset => 0, data => encode_base64($one, ''));
my $folder = encode('UTF-8', "$root/año & <b>x");
ok(!-e encode('UTF-8', "$root/año & <b>x/datos ñ.bin"), 'file does not appear until it is complete');
call('upload', @up, offset => length($one), data => encode_base64('end', ''), last => 1);
is(content("$folder/" . encode('UTF-8', 'datos ñ.bin')), $one . 'end', 'uploaded content is identical');
is((stat(_))[2] & 07777, 0644, 'normal permissions') if stat("$folder/" . encode('UTF-8', 'datos ñ.bin'));
fails(qr/already exists/, 'upload never overwrites', 'upload', @up, offset => 0, data => b64('x'), last => 1);
is(content("$folder/" . encode('UTF-8', 'datos ñ.bin')), $one . 'end', 'and the old file is intact');

call('upload', filepath => b64($root), name => b64('empty'), id => $id, offset => 0, last => 1);
is(-s "$root/empty", 0, 'empty file');
call('upload', filepath => b64($root), name => b64('gap'), id => $id, offset => 0, data => b64('abc'));
fails(qr/out of order/, 'missing piece is refused', 'upload',
    filepath => b64($root), name => b64('gap'), id => $id, offset => 9, data => b64('x'));
ok(!-e "$root/.upload-$id", 'failed upload leaves nothing behind');

# a folder owned by another user cannot redirect what root writes
SKIP: {
    skip 'needs root', 6 if $> != 0;
    mkdir("$root/user"); chown(1000, 1000, "$root/user");
    open(my $fh, '>', "$root/secret"); print $fh 'secret'; close($fh);
    symlink("$root/secret", "$root/user/.upload-$id");
    fails(qr/cannot write/, 'link as upload file is refused', 'upload',
        filepath => b64("$root/user"), name => b64('a'), id => $id, offset => 0, data => b64('x'), last => 1);
    fails(qr/cannot write/, 'also in later pieces', 'upload',
        filepath => b64("$root/user"), name => b64('a'), id => $id, offset => 6, data => b64('x'), last => 1);
    is(content("$root/secret"), 'secret', 'target of the link is intact');
    unlink("$root/user/.upload-$id");
    open($fh, '>', "$root/user/.upload-$id"); close($fh); chown(1000, 1000, "$root/user/.upload-$id");
    fails(qr/was changed/, "someone else's upload file is refused", 'upload',
        filepath => b64("$root/user"), name => b64('a'), id => $id, offset => 6, data => b64('x'), last => 1);
    call('upload', filepath => b64("$root/user"), name => b64('mine'), id => $id, offset => 0, data => b64('x'), last => 1);
    call('mkdir', filepath => b64("$root/user"), name => b64('dir'));
    is((stat("$root/user/mine"))[4], 1000, 'file belongs to the owner of the folder');
    is((stat("$root/user/dir"))[4], 1000, 'so does a new folder');
}

# links
symlink('/nowhere', "$root/broken"); symlink('empty', "$root/link"); symlink('/etc', "$root/etc-link");
%entry = map { $_->{text} => $_ } call('list', filepath => b64($root))->@*;
is_deeply([map { $entry{$_}->{type} } qw(broken link etc-link)], ['l', 'f', 'd'], 'links act as their target');

# download
fails(qr/only regular files/, "no download of $_", 'download', filepath => b64($_))
    for ('/etc', '/dev/zero', '/proc/kmsg', "$root/none");
SKIP: {
    skip 'needs root', 2 if $> != 0;
    no warnings 'redefine';
    my ($worker, $pid);
    local *PVE::RPCEnvironment::get = sub { return bless {}, 'FakeEnv' };
    no warnings "once";
    *FakeEnv::get_user = sub { return 'root@pam' };
    *FakeEnv::fork_worker = sub { $worker = $_[4] };
    my ($source) = ($ARGV[0] // "$folder/" . encode('UTF-8', 'datos ñ.bin')) =~ m/^(.*)$/s;
    my $res = call('download', filepath => encode_base64($source, ''))->{download};
    if (!($pid = fork())) { open(STDOUT, '>', '/dev/null'); $worker->(); POSIX::_exit(0); }
    select(undef, undef, undef, 0.5);
    open(my $pipe, '<:raw', $res->{path}) or die "pipe: $!";
    my $got = Digest::SHA->new(256)->addfile($pipe)->hexdigest;
    waitpid($pid, 0);
    is($got, Digest::SHA->new(256)->addfile($source, 'b')->hexdigest, 'downloaded content is identical');
    ok(!-e $res->{path}, 'pipe is removed');
}

done_testing();

package PVE::API2::ClaudePanelFiles;

# API behind the "Files" tab: list, download, upload and create folders.
# It never deletes, renames or overwrites a user's file.
#
# Runs as root. No method has a 'permissions' entry, so Proxmox allows only root@pam,
# who already has a root shell. Paths travel as base64 because file names are raw bytes.

use strict;
use warnings;

use Cwd ();
use Encode ();
use Fcntl qw(:DEFAULT :mode);
use File::Copy ();
use MIME::Base64 qw(decode_base64 encode_base64);

use PVE::Exception qw(raise_param_exc);
use PVE::JSONSchema qw(get_standard_option);
use PVE::PBSClient;
use PVE::RESTHandler;
use PVE::RPCEnvironment;

use base qw(PVE::RESTHandler);

my $path_property = {
    type => 'string',
    maxLength => 8192,
    description => "Absolute path in base64, or '/'.",
};
my $name_property = {
    type => 'string',
    maxLength => 1024,
    description => "File or folder name in base64, without a path.",
};

sub decode_path {
    my ($value) = @_;
    my $path = $value eq '/' ? '/' : decode_base64($value);
    $path =~ m!\A(/[^\0]*)\z! or raise_param_exc({ filepath => "invalid path" });
    return $1;
}

sub decode_name {
    my ($value) = @_;
    decode_base64($value) =~ m!\A([^/\0]{1,255})\z! or raise_param_exc({ name => "invalid name" });
    my $name = $1;
    raise_param_exc({ name => "invalid name" }) if $name eq '.' || $name eq '..';
    return $name;
}

# Work relative to the opened folder, so nobody can swap it for a link halfway through.
sub in_folder {
    my ($path, $code) = @_;
    chdir($path) or die "cannot open folder: $!\n";
    my $res = eval { $code->() };
    my $err = $@;
    chdir('/');
    die $err if $err;
    return $res;
}

# New files belong to the owner of the folder they are in, like the files next to them.
sub give_to_folder_owner {
    my ($fh) = @_;
    my ($uid, $gid) = (stat('.'))[4, 5];
    chown($uid, $gid, $fh) or die "cannot set the owner: $!\n";
}

__PACKAGE__->register_method({
    name => 'index',
    path => '',
    method => 'GET',
    description => "Directory index.",
    parameters => {
        additionalProperties => 0,
        properties => { node => get_standard_option('pve-node') },
    },
    returns => {
        type => 'array',
        items => { type => 'object', properties => {} },
        links => [{ rel => 'child', href => "{name}" }],
    },
    code => sub { return [map { { name => $_ } } qw(list download upload mkdir)] },
});

__PACKAGE__->register_method({
    name => 'list',
    path => 'list',
    method => 'GET',
    protected => 1,
    proxyto => 'node',
    description => "List a folder.",
    parameters => {
        additionalProperties => 0,
        properties => {
            node => get_standard_option('pve-node'),
            filepath => $path_property,
        },
    },
    returns => { type => 'array', items => { type => 'object', properties => {} } },
    code => sub {
        my ($param) = @_;
        my $dir = decode_path($param->{filepath});
        return in_folder(
            $dir,
            sub {
                opendir(my $dh, '.') or die "cannot read folder: $!\n";
                my $res = [];
                for my $name (readdir($dh)) {
                    next if $name eq '.' || $name eq '..';
                    # links act as what they point to; broken links are shown as links
                    my @st = stat($name);
                    @st = lstat($name) if !@st;
                    next if !@st; # gone meanwhile
                    my $mode = $st[2];
                    my $type =
                        S_ISDIR($mode) ? 'd'
                        : S_ISREG($mode) ? 'f'
                        : S_ISLNK($mode) ? 'l'
                        : S_ISBLK($mode) ? 'b'
                        : S_ISCHR($mode) ? 'c'
                        : S_ISFIFO($mode) ? 'p'
                        : 's';
                    my $entry = {
                        filepath => encode_base64(($dir eq '/' ? '' : $dir) . "/$name", ''),
                        text => Encode::decode('UTF-8', $name),
                        type => $type,
                        leaf => $type eq 'd' ? 0 : 1,
                        mtime => int($st[9]),
                    };
                    $entry->{size} = int($st[7]) if $type eq 'f';
                    push @$res, $entry;
                }
                return $res;
            },
        );
    },
});

__PACKAGE__->register_method({
    name => 'download',
    path => 'download',
    method => 'GET',
    protected => 1,
    proxyto => 'node',
    download_allowed => 1,
    description => "Download a file.",
    parameters => {
        additionalProperties => 0,
        properties => {
            node => get_standard_option('pve-node'),
            filepath => $path_property,
        },
    },
    returns => { type => 'any' },
    code => sub {
        my ($param) = @_;
        my $path = decode_path($param->{filepath});
        my $real = Cwd::abs_path($path) // '';
        die "only regular files can be downloaded\n"
            if !-f $real || $real =~ m!^/(?:proc|sys|dev)/!;

        # Same method as Proxmox's own backup file restore: a worker feeds a pipe that
        # the web server streams, so big files do not fill the memory.
        my $fifo = PVE::PBSClient::file_restore_extract_prepare();
        my $rpcenv = PVE::RPCEnvironment::get();
        $rpcenv->fork_worker(
            'filedownload',
            undef,
            $rpcenv->get_user(),
            sub {
                print "Download of $real\n";
                local $SIG{PIPE} = 'IGNORE';
                eval {
                    local $SIG{ALRM} = sub { die "nobody read the file\n" };
                    alarm(30);
                    sysopen(my $out, $fifo, O_WRONLY) or die "cannot open the pipe: $!\n";
                    alarm(0);
                    File::Copy::copy($real, $out, 1024 * 1024) or die "copy failed: $!\n";
                    close($out) or die "copy failed: $!\n";
                };
                my $err = $@;
                alarm(0);
                unlink($fifo);
                rmdir($1) if $fifo =~ m!^(.+)/[^/]+$!;
                die $err if $err;
            },
        );
        return {
            download => {
                path => $fifo,
                stream => 1,
                'content-type' => 'application/octet-stream',
            },
        };
    },
});

__PACKAGE__->register_method({
    name => 'mkdir',
    path => 'mkdir',
    method => 'POST',
    protected => 1,
    proxyto => 'node',
    description => "Create a folder.",
    parameters => {
        additionalProperties => 0,
        properties => {
            node => get_standard_option('pve-node'),
            filepath => $path_property,
            name => $name_property,
        },
    },
    returns => { type => 'null' },
    code => sub {
        my ($param) = @_;
        my $dir = decode_path($param->{filepath});
        my $name = decode_name($param->{name});
        in_folder(
            $dir,
            sub {
                mkdir($name, 0755) or die "cannot create the folder: $!\n";
                sysopen(my $fh, $name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                    or die "cannot open the new folder: $!\n";
                give_to_folder_owner($fh);
            },
        );
        return undef;
    },
});

# The Proxmox web server accepts file uploads only for storages, and at most 512 KiB in a
# normal request. So the browser sends the file in pieces.
# shortcut: an upload cut by a lost connection leaves a hidden .upload-* file, clean them up
# here if that becomes common.
__PACKAGE__->register_method({
    name => 'upload',
    path => 'upload',
    method => 'POST',
    protected => 1,
    proxyto => 'node',
    description => "Add one piece of a new file. The last piece puts the file in place.",
    parameters => {
        additionalProperties => 0,
        properties => {
            node => get_standard_option('pve-node'),
            filepath => $path_property,
            name => $name_property,
            id => { type => 'string', pattern => '[0-9a-f]{32}', description => "Upload ID." },
            offset => { type => 'integer', minimum => 0, description => "Position of this piece." },
            data => { type => 'string', optional => 1, description => "The piece, in base64." },
            last => { type => 'boolean', optional => 1, default => 0, description => "Last piece." },
        },
    },
    returns => { type => 'null' },
    code => sub {
        my ($param) = @_;
        my $dir = decode_path($param->{filepath});
        my $name = decode_name($param->{name});
        my ($id) = $param->{id} =~ m/\A([0-9a-f]{32})\z/ or raise_param_exc({ id => "invalid" });
        my $data = decode_base64($param->{data} // '');
        my $tmp = ".upload-$id";

        in_folder(
            $dir,
            sub {
                my $flags = O_WRONLY | O_NOFOLLOW;
                $flags |= O_CREAT | O_EXCL if $param->{offset} == 0;
                die "a file with that name already exists\n" if lstat($name);
                sysopen(my $fh, $tmp, $flags, 0600) or die "cannot write here: $!\n";
                eval {
                    my @st = stat($fh);
                    # still the file we created, not one put there by the folder's owner
                    die "upload file was changed\n"
                        if !S_ISREG($st[2]) || $st[3] != 1 || $st[4] != $>;
                    die "pieces out of order\n" if $st[7] != $param->{offset};
                    sysseek($fh, 0, 2);
                    my $written = syswrite($fh, $data);
                    die "write failed: " . ($! || 'disk full') . "\n"
                        if !defined($written) || $written != length($data);
                    if ($param->{last}) {
                        chmod(0644, $fh) or die "cannot set permissions: $!\n";
                        give_to_folder_owner($fh);
                        close($fh) or die "write failed: $!\n";
                        die "a file with that name already exists\n" if lstat($name);
                        rename($tmp, $name) or die "cannot finish the upload: $!\n";
                    }
                };
                if (my $err = $@) {
                    unlink($tmp);
                    die $err;
                }
            },
        );
        return undef;
    },
});

1;

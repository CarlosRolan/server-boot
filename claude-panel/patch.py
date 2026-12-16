"""patch.py add|remove FILE.js FILE.pm : edit both files in place, or fail without writing."""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))

JS_AT = "        me.items = [];\n\n        Ext.apply(me, {\n            title: gettext('Node') + \" '\" + nodename + \"'\",\n"
JS_BLOCK = r"""
        // claude-panel begin
        if (Proxmox.UserName === 'root@pam' && caps.nodes['Sys.Console']) {
            let files = [];
            let pos = 0;
            let shown = '';
            let timer;
            let key = (f) => (f ? `${f.name}/${f.mtime}` : '');
            let request = (panel, params, success) =>
                Proxmox.Utils.API2Request({
                    url: `/nodes/${nodename}/claude_images`,
                    method: 'GET',
                    params,
                    success: (response) => !panel.destroyed && success(response.result.data),
                    failure: (response) =>
                        !panel.destroyed && panel.down('#name').setText(response.htmlStatus),
                });
            let show = function (panel) {
                let file = files[pos];
                panel.down('#newer').setDisabled(pos <= 0);
                panel.down('#older').setDisabled(pos >= files.length - 1);
                panel
                    .down('#name')
                    .setText(
                        file ? `${Ext.htmlEncode(file.name)} (${pos + 1}/${files.length})` : 'No images',
                    );
                if (key(file) === shown) {
                    return;
                }
                shown = key(file);
                let wanted = shown;
                if (!file) {
                    panel.down('image').setSrc('');
                    return;
                }
                request(panel, { name: file.name }, (data) => {
                    if (wanted === shown) {
                        panel.down('image').setSrc(data);
                    }
                });
            };
            let refresh = function (panel) {
                if (document.hidden || panel.collapsed) {
                    return;
                }
                request(panel, {}, (data) => {
                    let newest = key(files[0]);
                    let current = files[pos]?.name;
                    files = Ext.decode(data);
                    // jump to a new image, otherwise stay on the selected one
                    pos = key(files[0]) !== newest ? 0 : Math.max(0, files.findIndex((f) => f.name === current));
                    show(panel);
                });
            };
            let move = (step) =>
                function (button) {
                    pos += step;
                    show(button.up('#claudeImages'));
                };
            me.items.push({
                xtype: 'panel',
                title: 'Claude Code',
                iconCls: 'fa fa-asterisk',
                itemId: 'claude',
                layout: 'border',
                listeners: {
                    // the console only loads on 'activate', which nested panels do not get
                    boxready: (panel) => panel.down('pveNoVncConsole').fireEvent('activate'),
                },
                items: [
                    {
                        xtype: 'pveNoVncConsole',
                        region: 'center',
                        consoleType: 'cmd',
                        cmd: 'claude',
                        xtermjs: true,
                        nodename: nodename,
                    },
                    {
                        xtype: 'panel',
                        region: 'east',
                        itemId: 'claudeImages',
                        title: 'Images',
                        width: '40%',
                        split: true,
                        collapsible: true,
                        layout: 'fit',
                        items: [{ xtype: 'image', alt: '', style: { 'object-fit': 'contain' } }],
                        bbar: [
                            { itemId: 'newer', iconCls: 'fa fa-chevron-left', tooltip: 'Newer', handler: move(-1) },
                            '->',
                            { xtype: 'tbtext', itemId: 'name', text: '' },
                            '->',
                            { itemId: 'older', iconCls: 'fa fa-chevron-right', tooltip: 'Older', handler: move(1) },
                        ],
                        listeners: {
                            boxready: function (panel) {
                                shown = ''; // reopening the tab creates an empty image
                                refresh(panel);
                                timer = setInterval(() => refresh(panel), 3000);
                            },
                            destroy: () => clearInterval(timer),
                        },
                    },
                ],
            });
        }
"""
with open(os.path.join(HERE, "files-tab.js"), encoding="utf-8") as f:
    JS_BLOCK += f.read() + "        // claude-panel end\n"
PM_CMD_AT = "my $shell_cmd_map = {\n"
PM_CMD = """    # claude-panel begin
    'claude' => {
        cmd => ['/usr/bin/su', '--pty', '-c', '/usr/local/bin/claude-panel', '-', 'claude'],
    },
    # claude-panel end
"""
PM_API_AT = "__PACKAGE__->register_method({\n    name => 'termproxy',\n"
PM_API = r"""# claude-panel begin
use PVE::API2::ClaudePanelFiles;

__PACKAGE__->register_method({
    name => 'claude_images',
    path => 'claude_images',
    method => 'GET',
    protected => 1,
    proxyto => 'node',
    # No 'permissions' entry: Proxmox then allows only root@pam.
    description => "List Claude's images as JSON, or get one as a data URL.",
    parameters => {
        additionalProperties => 0,
        properties => {
            node => get_standard_option('pve-node'),
            name => { type => 'string', optional => 1, maxLength => 200 },
        },
    },
    returns => { type => 'string' },
    code => sub {
        my ($param) = @_;
        # Files are read as user claude, so a link there cannot expose root's files.
        my $cmd = ['/usr/sbin/runuser', '-u', 'claude', '--', '/usr/local/bin/claude-panel', '--images'];
        if (defined($param->{name})) {
            $param->{name} =~ m/^([A-Za-z0-9_][A-Za-z0-9_ .()-]*)$/
                or raise_param_exc({ name => 'invalid image name' });
            push @$cmd, $1;
        }
        my $out = '';
        PVE::Tools::run_command($cmd, outfunc => sub { $out .= shift }, timeout => 10);
        return $out;
    },
});
__PACKAGE__->register_method({
    subclass => 'PVE::API2::ClaudePanelFiles',
    path => 'claude_files',
});
# claude-panel end

"""


def strip(text):
    text = re.sub(r"\n        // claude-panel begin\n.*?// claude-panel end\n", "", text, flags=re.S)
    text = re.sub(r"^ *# claude-panel begin\n.*?# claude-panel end\n(?:(?=\n)\n)?", "", text, flags=re.S | re.M)
    # first version of this patch
    return re.sub(r"    'claude' => \{ # claude-panel\n.*?\n    \},\n", "", text, flags=re.S)


def insert(path, text, at, new):
    if text.count(at) != 1:
        sys.exit(f"{path}: Proxmox code has changed, nothing changed")
    return text.replace(at, new)


mode, js, pm = sys.argv[1:]
result = {}
for path in (js, pm):
    result[path] = strip(open(path, encoding="utf-8", newline="").read())
    if "claude-panel" in result[path]:
        sys.exit(f"{path}: unexpected claude-panel text, nothing changed")
if mode == "add":
    first = "        me.items = [];\n"
    result[js] = insert(js, result[js], JS_AT, first + JS_BLOCK + JS_AT[len(first):])
    result[pm] = insert(pm, result[pm], PM_CMD_AT, PM_CMD_AT + PM_CMD)
    result[pm] = insert(pm, result[pm], PM_API_AT, PM_API + PM_API_AT)
for path, text in result.items():
    open(path, "w", encoding="utf-8", newline="").write(text)

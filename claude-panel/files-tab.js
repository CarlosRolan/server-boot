        if (Proxmox.UserName === 'root@pam' && caps.nodes['Sys.Console']) {
            let api = `/nodes/${nodename}/claude_files`;
            // names are raw bytes on the server, so paths and names travel as base64
            let encode = (bytes) => btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join(''));
            let encodeText = (text) => encode(new TextEncoder().encode(text));
            let decodePath = (path) =>
                path === '/'
                    ? '/'
                    : new TextDecoder().decode(Uint8Array.from(atob(path), (c) => c.charCodeAt(0)));
            let showError = (error) =>
                Ext.Msg.alert(gettext('Error'), error.htmlStatus ?? Ext.htmlEncode(String(error)));
            let selected = (tree) => tree.getSelection()[0] ?? tree.getRootNode();
            let folderOf = (tree) => {
                let node = selected(tree);
                return node.data.type === 'd' ? node : node.parentNode;
            };
            let reload = (tree, node) => {
                if (tree.destroyed) {
                    return;
                }
                // keep the folder selected, or the next upload would go to /
                tree.setSelection(node);
                tree.getStore().load({ node, callback: () => !tree.destroyed && node.expand() });
            };
            let upload = async function (tree, file) {
                let folder = folderOf(tree);
                let name = Ext.htmlEncode(file.name);
                let id = Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) =>
                    b.toString(16).padStart(2, '0'),
                ).join('');
                // In base64 this stays below the 512 KiB request limit of the web server.
                let size = 256 * 1024;
                Ext.MessageBox.progress(gettext('Upload'), name);
                try {
                    let offset = 0;
                    do {
                        let piece = new Uint8Array(await file.slice(offset, offset + size).arrayBuffer());
                        let end = offset + piece.length;
                        await Proxmox.Async.api2({
                            url: `${api}/upload`,
                            method: 'POST',
                            // JSON: form encoding can triple the size of base64
                            jsonData: {
                                filepath: folder.data.filepath,
                                name: encodeText(file.name),
                                id,
                                offset,
                                data: encode(piece),
                                last: end >= file.size ? 1 : 0,
                            },
                        });
                        offset = end;
                        Ext.MessageBox.updateProgress(
                            file.size ? offset / file.size : 1,
                            `${Proxmox.Utils.format_size(offset)} / ${Proxmox.Utils.format_size(file.size)}`,
                        );
                    } while (offset < file.size);
                    Ext.MessageBox.hide();
                    reload(tree, folder);
                } catch (error) {
                    Ext.MessageBox.hide();
                    showError(error);
                }
            };
            me.items.push({
                xtype: 'treepanel',
                title: 'Files',
                iconCls: 'fa fa-folder-open-o',
                itemId: 'claudeFiles',
                scrollable: true,
                store: {
                    model: 'proxmox-file-tree',
                    nodeParam: 'filepath',
                    folderSort: true,
                    sorters: 'text',
                    root: { id: '/', filepath: '/', text: nodename, type: 'd', expanded: true },
                    proxy: { type: 'proxmox', appendId: false, url: `/api2/json${api}/list` },
                    listeners: {
                        load: (store, records, success, operation) =>
                            success ||
                            showError({
                                htmlStatus: Ext.htmlEncode(
                                    Proxmox.Utils.getResponseErrorMessage(operation.getError()),
                                ),
                            }),
                    },
                },
                columns: [
                    {
                        xtype: 'treecolumn',
                        text: gettext('Name'),
                        dataIndex: 'text',
                        flex: 1,
                        renderer: Ext.htmlEncode,
                    },
                    { text: gettext('Size'), dataIndex: 'sizedisplay', align: 'end', sortable: false },
                    {
                        xtype: 'datecolumn',
                        text: gettext('Modified'),
                        dataIndex: 'mtime',
                        format: 'Y-m-d H:i:s',
                        width: 170,
                    },
                ],
                tbar: [
                    {
                        text: gettext('Reload'),
                        iconCls: 'fa fa-refresh',
                        handler: (button) => {
                            let tree = button.up('treepanel');
                            reload(tree, folderOf(tree));
                        },
                    },
                    {
                        text: gettext('Download'),
                        itemId: 'download',
                        iconCls: 'fa fa-download',
                        disabled: true,
                        handler: (button) => {
                            let file = selected(button.up('treepanel')).data;
                            let path = encodeURIComponent(file.filepath);
                            Proxmox.Utils.downloadAsFile(
                                `/api2/json${api}/download?filepath=${path}`,
                                file.text,
                            );
                        },
                    },
                    {
                        xtype: 'filebutton',
                        text: gettext('Upload'),
                        iconCls: 'fa fa-upload',
                        listeners: {
                            change: function (button, event) {
                                let file = event.event.target.files[0];
                                let tree = button.up('treepanel');
                                button.reset();
                                if (file) {
                                    upload(tree, file);
                                }
                            },
                        },
                    },
                    {
                        text: 'New folder',
                        iconCls: 'fa fa-folder-o',
                        handler: (button) => {
                            let tree = button.up('treepanel');
                            let folder = folderOf(tree);
                            Ext.Msg.prompt('New folder', gettext('Name'), (answer, name) => {
                                if (answer !== 'ok' || !name) {
                                    return;
                                }
                                Proxmox.Async.api2({
                                    url: `${api}/mkdir`,
                                    method: 'POST',
                                    params: { filepath: folder.data.filepath, name: encodeText(name) },
                                }).then(() => reload(tree, folder), showError);
                            });
                        },
                    },
                    '->',
                    { xtype: 'tbtext', itemId: 'path', text: '/' },
                ],
                listeners: {
                    selectionchange: (selection, [node]) => {
                        let tree = selection.view.ownerCt;
                        tree.down('#download').setDisabled(node?.data.type !== 'f');
                        tree.down('#path').setText(
                            Ext.htmlEncode(node ? decodePath(node.data.filepath) : '/'),
                        );
                    },
                },
            });
        }

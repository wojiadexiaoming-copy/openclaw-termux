import 'dart:io';
import 'package:flutter/material.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'package:openclaw/services/native_bridge.dart';
import 'file_editor_screen.dart';

class ConfigExplorerScreen extends StatefulWidget {
  const ConfigExplorerScreen({super.key});

  @override
  State<ConfigExplorerScreen> createState() => _ConfigExplorerScreenState();
}

class _ConfigExplorerScreenState extends State<ConfigExplorerScreen> {
  bool _loading = true;
  List<File> _files = [];
  String? _error;
  Directory? _openclawDir;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    try {
      final filesDirStr = await NativeBridge.getFilesDir();
      final dir = Directory('$filesDirStr/rootfs/ubuntu/root/.openclaw');
      
      if (!await dir.exists()) {
        setState(() {
          _loading = false;
          _files = [];
          _openclawDir = dir;
        });
        return;
      }

      final items = dir.listSync();
      final List<File> validFiles = [];

      for (var item in items) {
        if (item is File) {
          validFiles.add(item);
        }
      }

      // Sort files alphabetically
      validFiles.sort((a, b) => a.path.compareTo(b.path));

      setState(() {
        _loading = false;
        _files = validFiles;
        _openclawDir = dir;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  String _getFilename(File file) {
    return file.uri.pathSegments.last;
  }

  String _getFileExtension(File file) {
    final name = _getFilename(file);
    final idx = name.lastIndexOf('.');
    if (idx < 0) return '';
    return name.substring(idx + 1).toLowerCase();
  }

  IconData _getFileIcon(File file) {
    final ext = _getFileExtension(file);
    switch (ext) {
      case 'json':
        return Icons.data_object;
      case 'js':
        return Icons.javascript;
      case 'sh':
        return Icons.terminal;
      default:
        return Icons.insert_drive_file;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.configExplorer),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: AppStrings.restart, // or "Refresh", reuse restart
            onPressed: () {
              setState(() {
                _loading = true;
                _error = null;
              });
              _loadFiles();
            },
          ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(AppStrings.loadingFiles),
                ],
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline,
                            size: 48,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(height: 16),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _loadFiles();
                          },
                          icon: const Icon(Icons.refresh),
                          label: Text(AppStrings.retry),
                        ),
                      ],
                    ),
                  ),
                )
              : _files.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.folder_open,
                            size: 64,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant
                                .withOpacity(0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            AppStrings.emptyDirectory,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (_openclawDir != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _openclawDir!.path,
                              style: Theme.of(context).textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _files.length,
                      itemBuilder: (context, index) {
                        final file = _files[index];
                        final filename = _getFilename(file);
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Icon(
                              _getFileIcon(file),
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          title: Text(filename),
                          subtitle: Text(
                            file.path,
                            style: const TextStyle(fontSize: 10),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FileEditorScreen(filePath: file.path),
                              ),
                            ).then((_) => _loadFiles());
                          },
                        );
                      },
                    ),
    );
  }
}

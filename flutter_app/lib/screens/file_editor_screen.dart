import 'dart:io';
import 'package:flutter/material.dart';
import 'package:openclaw/l10n/app_strings.dart';

class FileEditorScreen extends StatefulWidget {
  final String filePath;

  const FileEditorScreen({super.key, required this.filePath});

  @override
  State<FileEditorScreen> createState() => _FileEditorScreenState();
}

class _FileEditorScreenState extends State<FileEditorScreen> {
  final _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _filename = '';

  @override
  void initState() {
    super.initState();
    final file = File(widget.filePath);
    _filename = file.uri.pathSegments.last;
    _loadFile();
  }

  Future<void> _loadFile() async {
    try {
      final file = File(widget.filePath);
      if (await file.exists()) {
        final content = await file.readAsString();
        _controller.text = content;
      }
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveFile() async {
    if (_saving) return;
    setState(() {
      _saving = true;
    });

    try {
      final file = File(widget.filePath);
      
      // Auto-Backup Logic
      if (await file.exists()) {
        final parentDir = file.parent.path;
        final backupsDir = Directory('$parentDir/backups');
        if (!await backupsDir.exists()) {
          await backupsDir.create();
        }
        
        final now = DateTime.now();
        final timestamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
        final backupFile = File('${backupsDir.path}/${_filename}_$timestamp.bak');
        
        await file.copy(backupFile.path);

        // Enforce 10 version cap for this specific file
        final backupList = backupsDir.listSync()
            .whereType<File>()
            .where((f) => f.path.contains(_filename) && f.path.endsWith('.bak'))
            .toList();
        
        if (backupList.length > 10) {
          backupList.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
          final toDelete = backupList.length - 10;
          for (int i = 0; i < toDelete; i++) {
            try {
              await backupList[i].delete();
            } catch (_) {}
          }
        }
      }

      // Write new content
      await file.writeAsString(_controller.text);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.saveSuccess)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${AppStrings.saveFailedText}: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  void _showHistory() async {
    final file = File(widget.filePath);
    final parentDir = file.parent.path;
    final backupsDir = Directory('$parentDir/backups');
    
    if (!await backupsDir.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No history found.')),
        );
      }
      return;
    }

    final backupList = backupsDir.listSync()
        .whereType<File>()
        .where((f) => f.path.contains(_filename) && f.path.endsWith('.bak'))
        .toList();

    if (backupList.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No history found.')),
        );
      }
      return;
    }

    // Sort newest first
    backupList.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.5,
          maxChildSize: 0.8,
          builder: (_, controller) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    AppStrings.versionHistory,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: controller,
                    itemCount: backupList.length,
                    itemBuilder: (context, index) {
                      final bkFile = backupList[index];
                      final timeInfo = bkFile.lastModifiedSync();
                      return ListTile(
                        leading: const Icon(Icons.history),
                        title: Text('${timeInfo.year}-${timeInfo.month.toString().padLeft(2, '0')}-${timeInfo.day.toString().padLeft(2, '0')} ${timeInfo.hour.toString().padLeft(2, '0')}:${timeInfo.minute.toString().padLeft(2, '0')}:${timeInfo.second.toString().padLeft(2, '0')}'),
                        subtitle: Text(bkFile.uri.pathSegments.last, style: const TextStyle(fontSize: 10)),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            Navigator.pop(context);
                            try {
                              final content = await bkFile.readAsString();
                              setState(() {
                                _controller.text = content;
                              });
                            } catch (_) {}
                          },
                          child: Text(AppStrings.restoreVersion),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_filename),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: AppStrings.versionHistory,
            onPressed: () {
              // hide keyboard before showing history
              FocusScope.of(context).unfocus();
              _showHistory();
            },
          ),
          FilledButton.icon(
            onPressed: _loading || _saving ? null : () {
              FocusScope.of(context).unfocus();
              _saveFile();
            },
            icon: _saving 
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.save),
            label: Text(AppStrings.saveChanges),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(AppStrings.loadingFiles),
              ],
            ))
          : _error != null
              ? Center(child: Text(_error!))
              : Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: TextField(
                    controller: _controller,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.all(12),
                    ),
                    textInputAction: TextInputAction.newline,
                  ),
                ),
    );
  }
}

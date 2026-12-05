import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';

/// Danh sach file am thanh da tao (trong thu muc app) + nghe lai.
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  List<FileSystemEntity> _files = [];
  final _player = AudioPlayer();
  String? _playingPath;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final dir = await getApplicationDocumentsDirectory();
    final audioDir = Directory('${dir.path}/audio');
    if (!await audioDir.exists()) {
      if (mounted) setState(() => _files = []);
      return;
    }
    final files = await audioDir.list().toList();
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    if (mounted) setState(() => _files = files);
  }

  Future<void> _play(File file) async {
    if (_playingPath == file.path) {
      await _player.stop();
      setState(() => _playingPath = null);
      return;
    }
    await _player.play(DeviceFileSource(file.path));
    setState(() => _playingPath = file.path);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('File am thanh'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
        ],
      ),
      body: _files.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Chua co file am thanh nao.\n'
                  'Mo 1 van ban / phu de, bam "Tao file am thanh (chay an)" '
                  'de tao file. File se xuat hien o day de nghe lai.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              itemCount: _files.length,
              itemBuilder: (context, i) {
                final f = _files[i] as File;
                final name = f.path.split('/').last;
                final size = f.statSync().size;
                final playing = _playingPath == f.path;
                return ListTile(
                  leading: Icon(playing ? Icons.volume_up : Icons.audiotrack),
                  title: Text(name),
                  subtitle: Text('${(size / 1024).toStringAsFixed(0)} KB'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                        onPressed: () => _play(f),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          await f.delete();
                          await _refresh();
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

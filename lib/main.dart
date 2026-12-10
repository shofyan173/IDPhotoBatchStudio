// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/photo_job.dart';
import 'models/photo_template.dart';
import 'services/photo_processor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IDPhotoBatchStudioApp());
}

class IDPhotoBatchStudioApp extends StatelessWidget {
  const IDPhotoBatchStudioApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ID Photo Batch Studio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF176B5B),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFFF5F7F8),
        ),
        home: const StudioHomePage(),
      );
}

class StudioHomePage extends StatefulWidget {
  const StudioHomePage({super.key});

  @override
  State<StudioHomePage> createState() => _StudioHomePageState();
}

class _StudioHomePageState extends State<StudioHomePage> {
  final List<PhotoJob> _jobs = [];
  final PhotoProcessor _processor = PhotoProcessor();
  PhotoTemplate _template = PhotoTemplate.presets[1];
  String? _outputRoot;
  bool _busy = false;
  String _message = 'Pilih foto atau folder kelas untuk memulai.';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('photo_template');
    if (raw != null) {
      try {
        _template = PhotoTemplate.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {
        // Invalid settings are ignored; the built-in 3x4 template is safe.
      }
    }
    _outputRoot = prefs.getString('output_root');
    if (mounted) setState(() {});
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('photo_template', jsonEncode(_template.toJson()));
    if (_outputRoot != null) {
      await prefs.setString('output_root', _outputRoot!);
    }
  }

  Future<void> _pickPhotos() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: false,
    );
    if (result == null) return;
    final existing = _jobs.map((job) => job.inputPath).toSet();
    final added = result.files
        .where((file) => file.path != null && !existing.contains(file.path))
        .map((file) => PhotoJob(
              inputPath: file.path!,
              fileName: file.name,
            ))
        .toList();
    setState(() {
      _jobs.addAll(added);
      _message = '${_jobs.length} foto berada dalam antrean.';
    });
  }

  Future<void> _pickFolder() async {
    final root = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Pilih folder kelas',
    );
    if (root == null) return;
    final files = <File>[];
    await for (final entity
        in Directory(root).list(recursive: true, followLinks: false)) {
      if (entity is File && _isImage(entity.path)) files.add(entity);
    }
    files.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    final existing = _jobs.map((job) => job.inputPath).toSet();
    final added = <PhotoJob>[];
    for (final file in files) {
      if (existing.contains(file.path)) continue;
      final relative = p.relative(p.dirname(file.path), from: root);
      added.add(PhotoJob(
        inputPath: file.path,
        fileName: p.basename(file.path),
        relativeFolder: relative == '.' ? '' : relative,
      ));
    }
    setState(() {
      _jobs.addAll(added);
      _message = '${added.length} foto ditambahkan dari folder kelas.';
    });
  }

  bool _isImage(String path) =>
      const ['.jpg', '.jpeg', '.png', '.webp', '.bmp']
          .contains(p.extension(path).toLowerCase());

  Future<void> _chooseOutput() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Pilih lokasi penyimpanan hasil',
    );
    if (selected != null) {
      setState(() => _outputRoot = selected);
      await _saveSettings();
    }
  }

  Future<String> _getOutputDirectory() async {
    final root =
        _outputRoot ?? (await getApplicationDocumentsDirectory()).path;
    final directory = p.join(root, 'IDPhotoBatchStudio_Exports');
    await Directory(directory).create(recursive: true);
    return directory;
  }

  Future<void> _processBatch() async {
    if (_busy || _jobs.isEmpty) return;
    setState(() {
      _busy = true;
      _message = 'Menyiapkan mesin AI offline...';
    });
    try {
      final output = await _getOutputDirectory();
      await _processor.initialize();
      for (var i = 0; i < _jobs.length; i++) {
        final job = _jobs[i];
        if (job.status == PhotoJobStatus.done) continue;
        setState(() {
          job.status = PhotoJobStatus.processing;
          _message = 'Memproses ${i + 1}/${_jobs.length}: ${job.fileName}';
        });
        try {
          job.outputPath = await _processor.process(
            job: job,
            template: _template,
            outputDirectory: output,
          );
          job.status = PhotoJobStatus.done;
          job.error = null;
        } catch (error) {
          job.status = error is FormatException
              ? PhotoJobStatus.review
              : PhotoJobStatus.failed;
          job.error = error.toString();
        }
        if (mounted) setState(() {});
      }
      final done =
          _jobs.where((job) => job.status == PhotoJobStatus.done).length;
      final review = _jobs
          .where((job) =>
              job.status == PhotoJobStatus.review ||
              job.status == PhotoJobStatus.failed)
          .length;
      setState(() => _message =
          'Selesai: $done berhasil • $review perlu diperiksa. Hasil: $output');
    } catch (error) {
      setState(() => _message = 'Proses tidak dapat dimulai: $error');
    } finally {
      await _processor.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useReferencePhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: false,
    );
    final imagePath = result?.files.single.path;
    if (imagePath == null) return;
    setState(() => _message = 'Menganalisis foto contoh secara offline...');
    try {
      _template = await _processor.templateFromReference(
        imagePath: imagePath,
        current: _template,
      );
      await _saveSettings();
      setState(() =>
          _message = 'Template komposisi berhasil diambil dari foto contoh.');
    } catch (error) {
      setState(() => _message = 'Foto contoh tidak dapat dianalisis: $error');
    } finally {
      await _processor.dispose();
    }
  }

  Future<void> _editTemplate() async {
    final result = await showModalBottomSheet<PhotoTemplate>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TemplateEditor(template: _template),
    );
    if (result != null) {
      setState(() => _template = result);
      await _saveSettings();
    }
  }

  Future<void> _editJob(PhotoJob job) async {
    if (_busy) return;
    final adjustment = await showModalBottomSheet<ManualCropAdjustment>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ManualCropEditor(job: job),
    );
    if (adjustment == null) return;
    final oldOutput = job.outputPath;
    setState(() {
      job.manualFaceCenterX = adjustment.centerX;
      job.manualEyeY = adjustment.eyeY;
      job.manualFaceHeight = adjustment.faceHeight;
      job.error = null;
    });

    if (job.status == PhotoJobStatus.done ||
        job.status == PhotoJobStatus.review ||
        job.status == PhotoJobStatus.failed) {
      await _reprocessJob(job, oldOutput: oldOutput);
    }
  }

  Future<void> _reprocessJob(PhotoJob job, {String? oldOutput}) async {
    setState(() {
      _busy = true;
      job.status = PhotoJobStatus.processing;
      _message = 'Memperbarui crop: ${job.fileName}';
    });
    try {
      final output = await _getOutputDirectory();
      await _processor.initialize();
      final newPath = await _processor.process(
        job: job,
        template: _template,
        outputDirectory: output,
      );
      job.outputPath = newPath;
      job.status = PhotoJobStatus.done;
      job.error = null;
      if (oldOutput != null && oldOutput != newPath) {
        final oldFile = File(oldOutput);
        if (await oldFile.exists()) await oldFile.delete();
      }
      _message = 'Crop manual berhasil diperbarui: ${job.fileName}';
    } catch (error) {
      job.status = error is FormatException
          ? PhotoJobStatus.review
          : PhotoJobStatus.failed;
      job.error = error.toString();
      _message = 'Foto perlu diperiksa: ${job.fileName}';
    } finally {
      await _processor.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearQueue() {
    if (_busy) return;
    setState(() {
      _jobs.clear();
      _message = 'Antrean dikosongkan.';
    });
  }

  @override
  void dispose() {
    _processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done =
        _jobs.where((job) => job.status == PhotoJobStatus.done).length;
    final review = _jobs
        .where((job) =>
            job.status == PhotoJobStatus.review ||
            job.status == PhotoJobStatus.failed)
        .length;
    final processed = done + review;
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ID Photo Batch Studio',
                style: TextStyle(fontWeight: FontWeight.w800)),
            Text('Offline • Android & Windows',
                style: TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Pengaturan template',
            onPressed: _busy ? null : _editTemplate,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _heroCard(processed),
                const SizedBox(height: 14),
                _templateCard(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickPhotos,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Pilih foto'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickFolder,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Pilih folder'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _queueCard(done, review),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _busy || _jobs.isEmpty ? null : _processBatch,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                      _busy ? 'SEDANG MEMPROSES...' : 'PROSES SEMUA FOTO'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _clearQueue,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('Kosongkan antrean'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Foto asli tidak diubah. Nama file siswa dan struktur subfolder kelas dipertahankan. Ketuk thumbnail untuk crop manual.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heroCard(int processed) => Card(
        color: const Color(0xFF123E37),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.offline_bolt, color: Color(0xFF9DE3C9)),
                  SizedBox(width: 8),
                  Text('PEMROSESAN LOKAL',
                      style: TextStyle(
                          color: Color(0xFF9DE3C9),
                          fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Ratusan foto.\nSatu standar komposisi.',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.15,
                    fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(_message,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              if (_busy) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _jobs.isEmpty ? null : processed / _jobs.length,
                  backgroundColor: Colors.white24,
                  color: const Color(0xFF9DE3C9),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _templateCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('TEMPLATE KOMPOSISI',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: PhotoTemplate.presets.any((item) =>
                              item.widthCm == _template.widthCm &&
                              item.heightCm == _template.heightCm)
                          ? PhotoTemplate.presets
                              .firstWhere((item) =>
                                  item.widthCm == _template.widthCm &&
                                  item.heightCm == _template.heightCm)
                              .name
                          : 'Custom',
                      decoration: const InputDecoration(
                        labelText: 'Ukuran foto',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        ...PhotoTemplate.presets.map((item) =>
                            DropdownMenuItem(
                                value: item.name, child: Text(item.name))),
                        const DropdownMenuItem(
                            value: 'Custom', child: Text('Custom')),
                      ],
                      onChanged: _busy
                          ? null
                          : (selected) {
                              if (selected == null) return;
                              final preset = PhotoTemplate.presets
                                  .where((item) => item.name == selected);
                              if (preset.isNotEmpty) {
                                setState(() {
                                  _template = _template.copyWith(
                                    name: preset.first.name,
                                    widthCm: preset.first.widthCm,
                                    heightCm: preset.first.heightCm,
                                    dpi: preset.first.dpi,
                                  );
                                });
                                _saveSettings();
                              } else {
                                _editTemplate();
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 13),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                        '${_template.pixelWidth} × ${_template.pixelHeight} px'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${_template.dpi} DPI • ${_template.outputFormat.toUpperCase()}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _editTemplate,
                    icon: const Icon(Icons.tune),
                    label: const Text('Atur komposisi'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _useReferencePhoto,
                    icon: const Icon(Icons.photo_camera_back_outlined),
                    label: const Text('Gunakan foto contoh'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _queueCard(int done, int review) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                      child: Text('ANTREAN & HASIL',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  Text('${_jobs.length} foto',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _stat('Menunggu', _jobs.length - done - review,
                      Icons.hourglass_empty),
                  _stat('Selesai', done, Icons.check_circle_outline),
                  _stat('Review', review, Icons.warning_amber_outlined),
                ],
              ),
              const SizedBox(height: 12),
              if (_jobs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('Belum ada foto yang dipilih.')),
                )
              else
                SizedBox(
                  height: 280,
                  child: GridView.builder(
                    itemCount: _jobs.length,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 150,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.78,
                    ),
                    itemBuilder: (context, index) {
                      final job = _jobs[index];
                      return InkWell(
                        onTap: _busy ? null : () => _editJob(job),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: Theme.of(context).dividerColor),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(job.outputPath ?? job.inputPath),
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const Icon(Icons.broken_image),
                                    ),
                                    Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: const EdgeInsets.all(5),
                                        child: _statusIcon(job.status),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(5),
                                child: Text(
                                  p.basenameWithoutExtension(job.fileName),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Text('Edit crop',
                                    style: TextStyle(
                                        fontSize: 10, color: Colors.blueGrey)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _chooseOutput,
                icon: const Icon(Icons.save_alt),
                label: Text(_outputRoot == null
                    ? 'Pilih lokasi hasil'
                    : 'Lokasi hasil dipilih'),
              ),
            ],
          ),
        ),
      );

  Widget _stat(String label, int value, IconData icon) => Expanded(
        child: Row(
          children: [
            Icon(icon,
                size: 17, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 5),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$value',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(label, style: const TextStyle(fontSize: 10)),
              ],
            ),
          ],
        ),
      );

  Widget _statusIcon(PhotoJobStatus status) {
    final (icon, color) = switch (status) {
      PhotoJobStatus.done => (Icons.check_circle, Colors.green),
      PhotoJobStatus.processing => (Icons.sync, Colors.blue),
      PhotoJobStatus.review => (Icons.warning, Colors.orange),
      PhotoJobStatus.failed => (Icons.error, Colors.red),
      PhotoJobStatus.waiting => (Icons.schedule, Colors.white),
    };
    return CircleAvatar(
      radius: 12,
      backgroundColor: Colors.black54,
      child: Icon(icon, size: 15, color: color),
    );
  }
}

class TemplateEditor extends StatefulWidget {
  const TemplateEditor({super.key, required this.template});
  final PhotoTemplate template;

  @override
  State<TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<TemplateEditor> {
  late PhotoTemplate value;
  late final TextEditingController _widthController;
  late final TextEditingController _heightController;

  @override
  void initState() {
    super.initState();
    value = widget.template;
    _widthController =
        TextEditingController(text: value.widthCm.toString());
    _heightController =
        TextEditingController(text: value.heightCm.toString());
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Atur komposisi foto',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _widthController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Lebar (cm)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _heightController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Tinggi (cm)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _slider('Tinggi kepala dalam foto',
                    value.headHeightFraction, 0.35, 0.78, (v) {
                  value = value.copyWith(headHeightFraction: v);
                }),
                _slider('Posisi garis mata dari atas',
                    value.eyeLineFraction, 0.20, 0.60, (v) {
                  value = value.copyWith(eyeLineFraction: v);
                }),
                _slider('Pusat wajah horizontal', value.centerXFraction,
                    0.20, 0.80, (v) {
                  value = value.copyWith(centerXFraction: v);
                }),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: value.outputFormat,
                  decoration: const InputDecoration(
                    labelText: 'Format hasil',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'jpg', child: Text('JPG')),
                    DropdownMenuItem(value: 'png', child: Text('PNG')),
                  ],
                  onChanged: (format) {
                    if (format != null) {
                      setState(
                          () => value = value.copyWith(outputFormat: format));
                    }
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ganti background'),
                  subtitle: const Text(
                      'Menggunakan segmentasi manusia offline.'),
                  value: value.replaceBackground,
                  onChanged: (v) => setState(
                      () => value = value.copyWith(replaceBackground: v)),
                ),
                if (value.replaceBackground)
                  Wrap(
                    spacing: 12,
                    children: [
                      _colorChoice(0xFFFFFFFF, 'Putih'),
                      _colorChoice(0xFF1976D2, 'Biru'),
                      _colorChoice(0xFFD32F2F, 'Merah'),
                    ],
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () {
                    final width =
                        double.tryParse(_widthController.text.replaceAll(',', '.'));
                    final height =
                        double.tryParse(_heightController.text.replaceAll(',', '.'));
                    if (width == null ||
                        height == null ||
                        width <= 0 ||
                        height <= 0 ||
                        width > 30 ||
                        height > 45) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Ukuran custom harus lebih dari 0 dan maksimal 30 × 45 cm.')),
                      );
                      return;
                    }
                    Navigator.pop(
                      context,
                      value.copyWith(
                        name: 'Custom',
                        widthCm: width,
                        heightCm: height,
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const Text('SIMPAN TEMPLATE'),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _slider(String label, double current, double min, double max,
          ValueChanged<double> update) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text('${(current * 100).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          Slider(
            value: current.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: (v) => setState(() => update(v)),
          ),
        ],
      );

  Widget _colorChoice(int color, String label) => ChoiceChip(
        label: Text(label),
        selected: value.backgroundColor == color,
        onSelected: (_) =>
            setState(() => value = value.copyWith(backgroundColor: color)),
      );
}

class ManualCropAdjustment {
  const ManualCropAdjustment({
    required this.centerX,
    required this.eyeY,
    required this.faceHeight,
  });
  final double centerX;
  final double eyeY;
  final double faceHeight;
}

class ManualCropEditor extends StatefulWidget {
  const ManualCropEditor({super.key, required this.job});
  final PhotoJob job;

  @override
  State<ManualCropEditor> createState() => _ManualCropEditorState();
}

class _ManualCropEditorState extends State<ManualCropEditor> {
  late double centerX;
  late double eyeY;
  late double faceHeight;

  @override
  void initState() {
    super.initState();
    centerX = widget.job.manualFaceCenterX ?? 0.5;
    eyeY = widget.job.manualEyeY ?? 0.40;
    faceHeight = widget.job.manualFaceHeight ?? 0.28;
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Batch Review • Crop manual',
                    style:
                        TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(widget.job.fileName,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(widget.job.inputPath),
                      height: 190,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(Icons.broken_image, size: 48),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _manualSlider('Pusat wajah horizontal', centerX, 0.10, 0.90,
                    (v) => setState(() => centerX = v)),
                _manualSlider('Posisi mata dari atas foto', eyeY, 0.10, 0.90,
                    (v) => setState(() => eyeY = v)),
                _manualSlider('Tinggi kepala terhadap foto', faceHeight, 0.08,
                    0.80, (v) => setState(() => faceHeight = v)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    ManualCropAdjustment(
                      centerX: centerX,
                      eyeY: eyeY,
                      faceHeight: faceHeight,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const Text('SIMPAN & GUNAKAN CROP MANUAL'),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _manualSlider(String label, double current, double min, double max,
          ValueChanged<double> update) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text('${(current * 100).round()}%'),
            ],
          ),
          Slider(
            value: current.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: update,
          ),
        ],
      );
}

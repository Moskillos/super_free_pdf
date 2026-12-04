import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_file_handler/open_file_handler.dart';

import 'pdf_editor_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loading = false;
  late final OpenFileHandler _openFileHandler;

  @override
  @override
  void initState() {
    super.initState();

    _openFileHandler = OpenFileHandler();

    _openFileHandler.listen(
          (file) async {
        try {
          final path = file.path;

          if (path == null) {
            debugPrint('Percorso del PDF non disponibile');
            return;
          }

          final bytes = await File(path).readAsBytes();

          if (!mounted) return;

          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PdfEditorScreen(
                initialBytes: bytes, fileName: file.name ?? "nuovo",
              ),
            ),
          );

          if (Platform.isIOS) {
            await _openFileHandler.releaseIosURIs();
          }
        } catch (e) {
          debugPrint('Errore apertura PDF esterno: $e');
        }
      },
      onError: (error) {
        debugPrint('Errore ricezione file: $error');
      },
    );
  }

  Future<void> _pickPdf() async {
    setState(() => _loading = true);

    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (picked == null) return;

      final bytes = await picked.readAsBytes();

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PdfEditorScreen(
            initialBytes: bytes,
            fileName: picked.name,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Errore apertura PDF: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Studio', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Informazioni',
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'PDF Studio',
              applicationVersion: '1.0.0',
              children: const [
                Text('Lettore, editor e strumento di firma PDF.'),
              ],
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9ECFF),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 58, color: Color(0xFF5267D8)),
                    SizedBox(height: 16),
                    Text('I tuoi PDF, in un solo posto',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                    SizedBox(height: 8),
                    Text(
                      'Apri un documento per leggerlo, aggiungere contenuti e firmarlo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF626B80), height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _loading ? null : _pickPdf,
                icon: _loading
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_rounded),
                label: Text(_loading ? 'Apertura...' : 'Apri un PDF'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(height: 18),
              const Text('STRUMENTI DISPONIBILI',
                  style: TextStyle(fontSize: 11, letterSpacing: 1.2,
                      fontWeight: FontWeight.w800, color: Color(0xFF7B8498))),
              const SizedBox(height: 12),
              const _FeatureTile(icon: Icons.menu_book_rounded, title: 'Leggi e cerca',
                  subtitle: 'Visualizzazione, zoom e ricerca nel documento'),
              const _FeatureTile(icon: Icons.edit_note_rounded, title: 'Aggiungi testo',
                  subtitle: 'Inserisci nuovo testo nelle pagine PDF'),
              const _FeatureTile(icon: Icons.draw_rounded, title: 'Firma',
                  subtitle: 'Disegna una firma e inseriscila nel documento'),
              const Text(
                'I documenti vengono elaborati localmente sul dispositivo.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF858DA0)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE9ECFF),
        foregroundColor: const Color(0xFF5267D8),
        child: Icon(icon),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
    );
  }
}

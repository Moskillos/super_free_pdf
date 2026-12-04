
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../services/interstitial_ad_manager.dart';
import '../services/pdf_service.dart';
import 'signature_screen.dart';

class PdfEditorScreen extends StatefulWidget {
  const PdfEditorScreen({
    super.key,
    required this.initialBytes,
    required this.fileName,
  });

  final Uint8List initialBytes;
  final String fileName;

  @override
  State<PdfEditorScreen> createState() => _PdfEditorScreenState();
}

class _PdfEditorScreenState extends State<PdfEditorScreen> {
  final PdfService _pdfService = PdfService();
  final PdfViewerController _viewerController = PdfViewerController();

  late Uint8List _originalBytes;
  late Uint8List _bytes;

  GlobalKey _viewerKey = GlobalKey();

  final List<PdfEditorElement> _elements = [];
  String? _selectedElementId;

  List<Size> _pageSizes = [];

  bool _busy = false;
  int _page = 1;
  int _pageCount = 0;

  // Elemento in fase di inserimento.
  String? _pendingType;
  String? _pendingText;
  Uint8List? _pendingSignature;

  Offset? _pendingPosition;
  Offset? _pendingPdfAnchor;
  Offset? _pendingScreenAnchor;
  Offset? _pendingPageOriginContent;

  double _pendingScale = 1.0;
  double _pendingWidth = 200;
  double _pendingHeight = 60;
  double _pendingFontSize = 20;
  double _pendingRotation = 0;

  int _pendingPageIndex = 0;

  double _initialPendingWidth = 200;
  double _initialPendingHeight = 60;
  double _initialPendingFontSize = 20;
  double _initialPendingRotation = 0;

  // Elemento già inserito in fase di modifica.
  double _initialElementX = 0;
  double _initialElementY = 0;
  double _initialElementWidth = 0;
  double _initialElementHeight = 0;
  double _initialElementFontSize = 0;
  double _initialElementRotation = 0;

  double _selectedScale = 1.0;

  @override
  void initState() {
    super.initState();

    _originalBytes = Uint8List.fromList(widget.initialBytes);
    _bytes = Uint8List.fromList(widget.initialBytes);

    _viewerController.addListener(_onViewerChanged);
  }

  @override
  void dispose() {
    _viewerController.removeListener(_onViewerChanged);
    _viewerController.dispose();
    super.dispose();
  }

  void _onViewerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  // ---------------------------------------------------------
  // DOCUMENTO E COORDINATE
  // ---------------------------------------------------------

  Future<void> _loadPageSizes() async {
    final document = PdfDocument(inputBytes: _originalBytes);

    try {
      final sizes = <Size>[];

      for (int i = 0; i < document.pages.count; i++) {
        final page = document.pages[i];
        sizes.add(Size(page.size.width, page.size.height));
      }

      if (!mounted) return;

      setState(() {
        _pageSizes = sizes;
        _pageCount = sizes.length;
      });
    } finally {
      document.dispose();
    }
  }

  double _scaleForPage(int pageIndex) {
    final viewerContext = _viewerKey.currentContext;

    if (viewerContext == null ||
        pageIndex < 0 ||
        pageIndex >= _pageSizes.length) {
      return 1.0;
    }

    final box = viewerContext.findRenderObject() as RenderBox;
    final pageWidth = _pageSizes[pageIndex].width;

    return box.size.width *
        _viewerController.zoomLevel /
        pageWidth;
  }

  Offset _pageOriginFromTap(PdfGestureDetails details, double scale) {
    final scroll = _viewerController.scrollOffset;

    return Offset(
      details.position.dx -
          details.pagePosition.dx * scale +
          scroll.dx,
      details.position.dy -
          details.pagePosition.dy * scale +
          scroll.dy,
    );
  }

  Offset _screenPositionForElement(PdfEditorElement element) {
    final scale = _scaleForPage(element.pageIndex);
    final origin = element.pageOriginContent ?? Offset.zero;
    final scroll = _viewerController.scrollOffset;

    return Offset(
      origin.dx - scroll.dx + element.x * scale,
      origin.dy - scroll.dy + element.y * scale,
    );
  }

  // ---------------------------------------------------------
  // AGGIUNTA TESTO
  // ---------------------------------------------------------

  Future<void> _addText() async {
    final text = await _showTextDialog(
      title: 'Aggiungi testo',
      initialText: '',
    );

    if (!mounted || text == null || text.trim().isEmpty) return;

    setState(() {
      _clearSelection();

      _pendingType = 'text';
      _pendingText = text.trim();
      _pendingSignature = null;

      _pendingPosition = null;
      _pendingPdfAnchor = null;
      _pendingScreenAnchor = null;
      _pendingPageOriginContent = null;

      _pendingWidth = 200;
      _pendingHeight = 60;
      _pendingFontSize = 20;
      _pendingRotation = 0;
    });

    _showMessage('Tocca il PDF per posizionare il testo.');
  }

  Future<String?> _showTextDialog({
    required String title,
    required String initialText,
  }) async {
    String value = initialText;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: TextFormField(
            autofocus: true,
            initialValue: initialText,
            maxLines: 5,
            onChanged: (text) => value = text,
            decoration: const InputDecoration(
              hintText: 'Scrivi il testo...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, value.trim());
              },
              child: const Text('Conferma'),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------
  // AGGIUNTA FIRMA
  // ---------------------------------------------------------

  Future<void> _addSignature() async {
    final strokes = await Navigator.of(context)
        .push<List<List<Offset>>>(
      MaterialPageRoute(
        builder: (_) => const SignatureScreen(),
      ),
    );

    if (!mounted || strokes == null || strokes.isEmpty) return;

    try {
      final png = await _pdfService.signatureToPng(strokes);

      setState(() {
        _clearSelection();

        _pendingType = 'signature';
        _pendingSignature = png;
        _pendingText = null;

        _pendingPosition = null;
        _pendingPdfAnchor = null;
        _pendingScreenAnchor = null;
        _pendingPageOriginContent = null;

        _pendingWidth = 180;
        _pendingHeight = 60;
        _pendingRotation = 0;
      });

      _showMessage('Tocca il PDF per posizionare la firma.');
    } catch (error) {
      _showMessage('Errore nella creazione della firma: $error');
    }
  }

  // ---------------------------------------------------------
  // POSIZIONAMENTO ELEMENTO NUOVO
  // ---------------------------------------------------------

  void _placePendingElement(PdfGestureDetails details) {
    if (details.pageNumber < 1 ||
        details.pageNumber > _pageSizes.length) {
      return;
    }

    final pageIndex = details.pageNumber - 1;
    final scale = _scaleForPage(pageIndex);

    setState(() {
      _pendingPosition = details.position;
      _pendingScreenAnchor = details.position;
      _pendingPdfAnchor = details.pagePosition;

      _pendingScale = scale;
      _pendingPageIndex = pageIndex;

      _pendingPageOriginContent =
          _pageOriginFromTap(details, scale);

      _page = details.pageNumber;
    });
  }

  void _onPendingScaleStart(ScaleStartDetails details) {
    _initialPendingWidth = _pendingWidth;
    _initialPendingHeight = _pendingHeight;
    _initialPendingFontSize = _pendingFontSize;
    _initialPendingRotation = _pendingRotation;
  }

  void _onPendingScaleUpdate(ScaleUpdateDetails details) {
    if (_pendingPosition == null) return;

    setState(() {
      _pendingPosition =
          _pendingPosition! + details.focalPointDelta;

      final factor = details.scale;

      _pendingWidth =
          (_initialPendingWidth * factor).clamp(60.0, 500.0);

      _pendingHeight =
          (_initialPendingHeight * factor).clamp(30.0, 400.0);

      if (_pendingType == 'text') {
        _pendingFontSize =
            (_initialPendingFontSize * factor).clamp(8.0, 60.0);
      }

      _pendingRotation = _initialPendingRotation +
          details.rotation * 180 / math.pi;
    });
  }

  // ---------------------------------------------------------
  // CONFERMA / ANNULLAMENTO ELEMENTO NUOVO
  // ---------------------------------------------------------

  void _confirmPendingElement() {
    if (_pendingType == null ||
        _pendingPosition == null ||
        _pendingPdfAnchor == null ||
        _pendingScreenAnchor == null ||
        _pendingPageOriginContent == null) {
      return;
    }

    final delta = _pendingPosition! - _pendingScreenAnchor!;
    final scale = _pendingScale;

    final pdfX = _pendingPdfAnchor!.dx + delta.dx / scale;
    final pdfY = _pendingPdfAnchor!.dy + delta.dy / scale;

    final element = PdfEditorElement(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      pageIndex: _pendingPageIndex,
      type: _pendingType!,
      text: _pendingText,
      image: _pendingSignature,
      x: pdfX,
      y: pdfY,
      width: _pendingWidth / scale,
      height: _pendingHeight / scale,
      fontSize: _pendingFontSize / scale,
      rotation: _pendingRotation,
      pageOriginContent: _pendingPageOriginContent,
    );

    setState(() {
      _elements.add(element);
      _selectedElementId = element.id;
      _clearPending();
    });

    _showMessage('Elemento aggiunto. Puoi selezionarlo per modificarlo.');
  }

  void _cancelPending() {
    setState(_clearPending);
  }

  void _clearPending() {
    _pendingType = null;
    _pendingText = null;
    _pendingSignature = null;

    _pendingPosition = null;
    _pendingPdfAnchor = null;
    _pendingScreenAnchor = null;
    _pendingPageOriginContent = null;
  }

  // ---------------------------------------------------------
  // SELEZIONE ELEMENTI ESISTENTI
  // ---------------------------------------------------------

  PdfEditorElement? get _selectedElement {
    if (_selectedElementId == null) return null;

    for (final element in _elements) {
      if (element.id == _selectedElementId) {
        return element;
      }
    }

    return null;
  }

  void _clearSelection() {
    _selectedElementId = null;
  }

  void _selectElement(PdfEditorElement element) {
    setState(() {
      _selectedElementId = element.id;
      _page = element.pageIndex + 1;
    });
  }

  void _onElementScaleStart(
      PdfEditorElement element,
      ScaleStartDetails details,
      ) {
    _selectElement(element);

    _initialElementX = element.x;
    _initialElementY = element.y;
    _initialElementWidth = element.width;
    _initialElementHeight = element.height;
    _initialElementFontSize = element.fontSize;
    _initialElementRotation = element.rotation;

    _selectedScale = _scaleForPage(element.pageIndex);
  }

  void _onElementScaleUpdate(
      PdfEditorElement element,
      ScaleUpdateDetails details,
      ) {
    if (_selectedElementId != element.id) return;

    final factor = details.scale;
    final delta = details.focalPointDelta;

    setState(() {
      element.x = _initialElementX + delta.dx / _selectedScale;
      element.y = _initialElementY + delta.dy / _selectedScale;

      element.width =
          (_initialElementWidth * factor).clamp(30.0, 600.0);

      element.height =
          (_initialElementHeight * factor).clamp(20.0, 500.0);

      if (element.type == 'text') {
        element.fontSize =
            (_initialElementFontSize * factor).clamp(6.0, 100.0);
      }

      if (element.type == 'signature') {
        element.height = _initialElementHeight *
            (element.width / _initialElementWidth);
      }

      element.rotation = _initialElementRotation +
          details.rotation * 180 / math.pi;
    });
  }

  // ---------------------------------------------------------
  // MODIFICA TESTO ESISTENTE
  // ---------------------------------------------------------

  Future<void> _editSelectedText() async {
    final element = _selectedElement;

    if (element == null || element.type != 'text') return;

    final updatedText = await _showTextDialog(
      title: 'Modifica testo',
      initialText: element.text ?? '',
    );

    if (!mounted || updatedText == null || updatedText.isEmpty) {
      return;
    }

    setState(() {
      element.text = updatedText;
    });
  }

  // ---------------------------------------------------------
  // DUPLICAZIONE / ELIMINAZIONE
  // ---------------------------------------------------------

  void _duplicateSelected() {
    final element = _selectedElement;
    if (element == null) return;

    final copy = PdfEditorElement(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      pageIndex: element.pageIndex,
      type: element.type,
      text: element.text,
      image: element.image == null
          ? null
          : Uint8List.fromList(element.image!),
      x: element.x + 15,
      y: element.y + 15,
      width: element.width,
      height: element.height,
      fontSize: element.fontSize,
      rotation: element.rotation,
      pageOriginContent: element.pageOriginContent,
    );

    setState(() {
      _elements.add(copy);
      _selectedElementId = copy.id;
    });
  }

  void _deleteSelected() {
    if (_selectedElementId == null) return;

    setState(() {
      _elements.removeWhere(
            (element) => element.id == _selectedElementId,
      );

      _selectedElementId = null;
    });

    _showMessage('Elemento eliminato.');
  }

  // ---------------------------------------------------------
  // FIRMA DIGITALE CON CERTIFICATO
  // ---------------------------------------------------------

  Future<void> _signWithCertificate() async {
    if (_pendingType != null) {
      _showMessage('Prima conferma o annulla l’elemento in inserimento.');
      return;
    }

    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['p12', 'pfx'],
    );

    if (picked == null) return;

    try {
      final certBytes = await picked.readAsBytes();

      String passwordValue = '';

      final password = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Password certificato'),
          content: TextField(
            obscureText: true,
            onChanged: (value) => passwordValue = value,
            decoration: const InputDecoration(
              labelText: 'Password P12/PFX',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                passwordValue,
              ),
              child: const Text('Firma PDF'),
            ),
          ],
        ),
      );

      if (password == null) return;

      await _runBusy(() async {
        // Prima incorporiamo tutti gli elementi grafici.
        final finalPdf = await _buildFinalPdf();

        // Poi applichiamo la firma crittografica.
        final signedPdf = await _pdfService.signWithCertificate(
          source: finalPdf,
          certificateBytes: certBytes,
          password: password,
          pageIndex: (_page - 1).clamp(0, _pageCount - 1),
        );

        if (!mounted) return;

        setState(() {
          // Il PDF firmato diventa il nuovo documento di base.
          _originalBytes = signedPdf;
          _bytes = signedPdf;

          // Gli elementi sono ormai incorporati.
          _elements.clear();
          _selectedElementId = null;

          // Ricrea il viewer per caricare il documento firmato.
          _viewerKey = GlobalKey();
        });

        await _loadPageSizes();
      });
    } catch (error) {
      _showMessage('Errore certificato: $error');
    }
  }

  // ---------------------------------------------------------
  // CREAZIONE PDF FINALE
  // ---------------------------------------------------------

  Future<Uint8List> _buildFinalPdf() async {
    if (_elements.isEmpty) {
      return Uint8List.fromList(_originalBytes);
    }

    return _pdfService.applyElements(
      source: _originalBytes,
      elements: _elements,
    );
  }

  // ---------------------------------------------------------
  // SALVATAGGIO
  // ---------------------------------------------------------

  Future<void> _save() async {
    await _runBusy(() async {
      final finalPdf = await _buildFinalPdf();

      final fileName = widget.fileName.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );

      if (Platform.isAndroid) {
        await FileSaver.instance.saveToDownloads(
          name: 'modificato_$fileName',
          bytes: finalPdf,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
      } else {
        await FileSaver.instance.saveAs(
          name: 'modificato_$fileName',
          bytes: finalPdf,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
      }

      _showMessage('PDF esportato correttamente.');
      InterstitialAdManager.showAd();
    });
  }

  // ---------------------------------------------------------
  // CONDIVISIONE
  // ---------------------------------------------------------

  Future<void> _share() async {
    if (_busy) return;

    await _runBusy(() async {
      final finalPdf = await _buildFinalPdf();

      final fileName =
          'condividi_${widget.fileName.replaceAll(RegExp(r"\.pdf$", caseSensitive: false), '')}.pdf';

      final file = await _pdfService.savePdf(
        finalPdf,
        fileName: fileName,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Documento PDF',
        ),
      );
    });
  }

  // ---------------------------------------------------------
  // OPERAZIONI E MESSAGGI
  // ---------------------------------------------------------

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      await action();
    } catch (error) {
      _showMessage('Operazione non riuscita: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _search() {
    showSearch(
      context: context,
      delegate: _PdfSearchDelegate(
        onSearch: (query) {
          _viewerController.searchText(query);
        },
      ),
    );
  }

  // ---------------------------------------------------------
  // OVERLAY ELEMENTO ESISTENTE
  // ---------------------------------------------------------

  Widget _buildElementOverlay(PdfEditorElement element) {
    final selected = element.id == _selectedElementId;
    final scale = _scaleForPage(element.pageIndex);

    final position = _screenPositionForElement(element);

    final width = element.width * scale;
    final height = element.height * scale;

    Widget content;

    if (element.type == 'text') {
      content = Container(
        width: width,
        height: height,
        alignment: Alignment.topLeft,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          border: Border.all(
            color: selected ? Colors.blue : Colors.transparent,
            width: 1.5,
          ),
          color: selected
              ? Colors.blue.withOpacity(0.06)
              : Colors.transparent,
        ),
        child: Text(
          element.text ?? '',
          style: TextStyle(
            color: const Color(0xFF191919),
            fontSize: element.fontSize * scale,
            height: 1.2,
          ),
        ),
      );
    } else {
      content = Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          border: Border.all(
            color: selected ? Colors.blue : Colors.transparent,
            width: 1.5,
          ),
          color: selected
              ? Colors.blue.withOpacity(0.06)
              : Colors.transparent,
        ),
        child: element.image == null
            ? const SizedBox()
            : Image.memory(
          element.image!,
          fit: BoxFit.contain,
        ),
      );
    }

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _selectElement(element),
        onScaleStart: (details) {
          _onElementScaleStart(element, details);
        },
        onScaleUpdate: (details) {
          _onElementScaleUpdate(element, details);
        },
        child: Transform.rotate(
          angle: element.rotation * math.pi / 180,
          alignment: Alignment.center,
          child: content,
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // OVERLAY ELEMENTO IN INSERIMENTO
  // ---------------------------------------------------------

  Widget _buildPendingOverlay() {
    if (_pendingPosition == null) {
      return const SizedBox.shrink();
    }

    Widget content;

    if (_pendingType == 'text') {
      content = Container(
        width: _pendingWidth,
        height: _pendingHeight,
        alignment: Alignment.topLeft,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.blue, width: 1.5),
          color: Colors.white.withOpacity(0.08),
        ),
        child: Text(
          _pendingText ?? '',
          style: TextStyle(
            color: const Color(0xFF191919),
            fontSize: _pendingFontSize,
            height: 1.2,
          ),
        ),
      );
    } else {
      content = Container(
        width: _pendingWidth,
        height: _pendingHeight,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.blue, width: 1.5),
          color: Colors.white.withOpacity(0.08),
        ),
        child: _pendingSignature == null
            ? const SizedBox()
            : Image.memory(
          _pendingSignature!,
          fit: BoxFit.contain,
        ),
      );
    }

    return Positioned(
      left: _pendingPosition!.dx,
      top: _pendingPosition!.dy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: _onPendingScaleStart,
        onScaleUpdate: _onPendingScaleUpdate,
        child: Transform.rotate(
          angle: _pendingRotation * math.pi / 180,
          child: content,
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // PANNELLO ELEMENTO SELEZIONATO
  // ---------------------------------------------------------

  Widget _buildSelectedPanel() {
    final element = _selectedElement;
    if (element == null || _pendingType != null) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              element.type == 'text'
                  ? 'Testo selezionato'
                  : 'Firma selezionata',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (element.type == 'text')
                  OutlinedButton.icon(
                    onPressed: _editSelectedText,
                    icon: const Icon(Icons.edit),
                    label: const Text('Modifica testo'),
                  ),
                OutlinedButton.icon(
                  onPressed: _duplicateSelected,
                  icon: const Icon(Icons.copy),
                  label: const Text('Duplica'),
                ),
                OutlinedButton.icon(
                  onPressed: _deleteSelected,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Elimina'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(_clearSelection);
                  },
                  icon: const Icon(Icons.close),
                  label: const Text('Deseleziona'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Trascina per spostare. Usa due dita per ridimensionare e ruotare.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // PANNELLO ELEMENTO NUOVO
  // ---------------------------------------------------------

  Widget _buildPendingPanel() {
    if (_pendingType == null) {
      return const SizedBox.shrink();
    }

    final isText = _pendingType == 'text';

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isText
                  ? 'Tocca il PDF per posizionare il testo.'
                  : 'Tocca il PDF per posizionare la firma.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text(
              'Trascina per spostare. Usa due dita per ridimensionare e ruotare.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelPending,
                    child: const Text('Annulla'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _pendingPosition == null
                        ? null
                        : _confirmPendingElement,
                    child: const Text('Conferma'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final selected = _selectedElement;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Cerca nel PDF',
            onPressed: _search,
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: 'Condividi',
            onPressed: _busy ? null : _share,
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Salva',
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.save_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),

          Expanded(
            child: Stack(
              children: [
                IgnorePointer(
                  ignoring: _pendingType != null &&
                      _pendingPosition != null,
                  child: SfPdfViewer.memory(
                    _bytes,
                    key: _viewerKey,
                    controller: _viewerController,
                    onDocumentLoaded: (details) async {
                      await _loadPageSizes();
                    },
                    onPageChanged: (details) {
                      setState(() {
                        _page = details.newPageNumber;
                      });
                    },
                    onTap: (details) {
                      if (_pendingType != null) {
                        if (_pendingPosition == null) {
                          _placePendingElement(details);
                        }
                      } else {
                        setState(_clearSelection);
                      }
                    },
                    canShowScrollHead: true,
                    canShowScrollStatus: true,
                  ),
                ),

                // Elementi già confermati.
                ..._elements
                    .where((element) =>
                element.pageIndex == _page - 1)
                    .map(_buildElementOverlay),

                // Elemento attualmente in inserimento.
                if (_pendingType != null)
                  _buildPendingOverlay(),

                // Pannello di conferma dell'elemento nuovo.
                if (_pendingType != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: _buildPendingPanel(),
                  ),
              ],
            ),
          ),

          // Pannello di modifica elemento selezionato.
          _buildSelectedPanel(),

          // Barra inferiore.
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFE7E9F0)),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        'Pagina $_page'
                            '${_pageCount > 0 ? ' di $_pageCount' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Pagina precedente',
                        onPressed: _page > 1
                            ? () => _viewerController.previousPage()
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Pagina successiva',
                        onPressed: _pageCount == 0 || _page < _pageCount
                            ? () => _viewerController.nextPage()
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy || _pendingType != null
                              ? null
                              : _addText,
                          icon: const Icon(Icons.text_fields),
                          label: const Text('Testo'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy || _pendingType != null
                              ? null
                              : _addSignature,
                          icon: const Icon(Icons.draw_outlined),
                          label: const Text('Disegnata'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy || _pendingType != null
                              ? null
                              : _signWithCertificate,
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text('Certificato'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------
// RICERCA PDF
// ---------------------------------------------------------

class _PdfSearchDelegate extends SearchDelegate<void> {
  _PdfSearchDelegate({required this.onSearch});

  final void Function(String) onSearch;

  @override
  String get searchFieldLabel => 'Cerca nel documento';

  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(
      onPressed: () => query = '',
      icon: const Icon(Icons.clear),
    ),
  ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back),
  );

  @override
  Widget buildResults(BuildContext context) {
    onSearch(query);

    return const Center(
      child: Text('Risultati della ricerca nel documento.'),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return const Center(
      child: Text('Inserisci una parola o una frase da cercare.'),
    );
  }
}

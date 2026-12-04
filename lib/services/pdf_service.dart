import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';


class PdfEditorElement {
  final String id;
  final int pageIndex;
  final String type; // text oppure signature

  String? text;
  Uint8List? image;

  double x;
  double y;
  double width;
  double height;
  double fontSize;
  double rotation;

  // Origine della pagina nelle coordinate del contenuto del viewer.
  Offset? pageOriginContent;

  PdfEditorElement({
    required this.id,
    required this.pageIndex,
    required this.type,
    this.text,
    this.image,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.fontSize = 20,
    this.rotation = 0,
    this.pageOriginContent,
  });
}


class PdfService {
  Future<Uint8List> addText({
    required Uint8List source,
    required String text,
    required int pageIndex,
    double x = 48,
    double y = 90,
    double fontSize = 16,
    double? width,
    double? height,
  }) async {
    final document = PdfDocument(inputBytes: source);

    try {
      if (pageIndex < 0 || pageIndex >= document.pages.count) {
        throw RangeError('Pagina non valida.');
      }

      final page = document.pages[pageIndex];

      final availableWidth = page.size.width - x - 24;
      final textWidth = (width ?? availableWidth)
          .clamp(1.0, availableWidth)
          .toDouble();

      final textHeight = height ?? (fontSize * 3.5);

      page.graphics.drawString(
        text,
        PdfStandardFont(PdfFontFamily.helvetica, fontSize),
        brush: PdfSolidBrush(PdfColor(25, 25, 25)),
        bounds: Rect.fromLTWH(
          x,
          y,
          textWidth,
          textHeight,
        ),
        format: PdfStringFormat(
          alignment: PdfTextAlignment.left,
          lineAlignment: PdfVerticalAlignment.top,
          wordWrap: PdfWordWrapType.word,
        ),
      );

      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }


  Future<Uint8List> addSignature({
    required Uint8List source,
    required Uint8List signaturePng,
    required int pageIndex,
    double x = 48,
    double y = 120,
    double width = 180,
    double height = 60,
    double rotation = 0,
  }) async {
    final document = PdfDocument(inputBytes: source);

    try {
      if (pageIndex < 0 || pageIndex >= document.pages.count) {
        throw RangeError('Pagina non valida.');
      }

      final page = document.pages[pageIndex];
      final graphics = page.graphics;

      final state = graphics.save();

      graphics.translateTransform(
        x + width / 2,
        y + height / 2,
      );

      graphics.rotateTransform(rotation);

      graphics.drawImage(
        PdfBitmap(signaturePng),
        Rect.fromLTWH(
          -width / 2,
          -height / 2,
          width,
          height,
        ),
      );

      graphics.restore(state);

      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }



  Future<Uint8List> signWithCertificate({
    required Uint8List source,
    required Uint8List certificateBytes,
    required String password,
    required int pageIndex,
    String reason = 'Documento firmato',
    String location = '',
    String contactInfo = '',
  }) async {
    final document = PdfDocument(inputBytes: source);
    try {
      if (pageIndex < 0 || pageIndex >= document.pages.count) {
        throw RangeError('Pagina non valida.');
      }
      final page = document.pages[pageIndex];
      final fieldName = 'PdfStudioSignature_${DateTime.now().microsecondsSinceEpoch}';
      final field = PdfSignatureField(
        page,
        fieldName,
        bounds: const Rect.fromLTWH(48, 120, 210, 65),
        signature: PdfSignature(
          certificate: PdfCertificate(certificateBytes, password),
          reason: reason,
          locationInfo: location,
          contactInfo: contactInfo,
          digestAlgorithm: DigestAlgorithm.sha256,
          cryptographicStandard: CryptographicStandard.cms,
        ),
      );
      document.form.fields.add(field);
      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }

  Future<File> savePdf(Uint8List bytes, {String fileName = 'documento_modificato.pdf'}) async {
    final directory = await getApplicationDocumentsDirectory();
    final safeName = fileName.toLowerCase().endsWith('.pdf') ? fileName : '$fileName.pdf';
    final file = File('${directory.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }


  Future<Uint8List> signatureToPng(
      List<List<Offset>> strokes, {
        int width = 900,
        int height = 300,
      }) async {
    final points = strokes.expand((stroke) => stroke).toList();

    if (points.isEmpty) {
      throw StateError('La firma è vuota.');
    }

    // Calcola i limiti effettivi della firma.
    double minX = points.map((p) => p.dx).reduce((a, b) => a < b ? a : b);
    double maxX = points.map((p) => p.dx).reduce((a, b) => a > b ? a : b);
    double minY = points.map((p) => p.dy).reduce((a, b) => a < b ? a : b);
    double maxY = points.map((p) => p.dy).reduce((a, b) => a > b ? a : b);

    const padding = 25.0;

    final contentWidth = (maxX - minX).clamp(1.0, double.infinity);
    final contentHeight = (maxY - minY).clamp(1.0, double.infinity);

    // Mantiene le proporzioni e lascia spazio intorno alla firma.
    final scale = [
      (width - padding * 2) / contentWidth,
      (height - padding * 2) / contentHeight,
    ].reduce((a, b) => a < b ? a : b);

    final scaledWidth = contentWidth * scale;
    final scaledHeight = contentHeight * scale;

    final offsetX = (width - scaledWidth) / 2;
    final offsetY = (height - scaledHeight) / 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final paint = Paint()
      ..color = const Color(0xFF172033)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;

      final transformed = stroke.map((p) {
        return Offset(
          (p.dx - minX) * scale + offsetX,
          (p.dy - minY) * scale + offsetY,
        );
      }).toList();

      if (transformed.length == 1) {
        canvas.drawCircle(
          transformed.first,
          paint.strokeWidth / 2,
          Paint()..color = paint.color,
        );
        continue;
      }

      final path = Path()
        ..moveTo(transformed.first.dx, transformed.first.dy);

      for (final point in transformed.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }

      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);

    final data = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );

    image.dispose();
    picture.dispose();

    if (data == null) {
      throw StateError('Impossibile creare l’immagine della firma.');
    }

    return data.buffer.asUint8List();
  }


  Future<Uint8List> applyElements({
    required Uint8List source,
    required List<PdfEditorElement> elements,
  }) async {
    final document = PdfDocument(inputBytes: source);

    try {
      for (final element in elements) {
        if (element.pageIndex < 0 ||
            element.pageIndex >= document.pages.count) {
          throw RangeError(
            'Pagina non valida per l’elemento ${element.id}.',
          );
        }

        final page = document.pages[element.pageIndex];
        final graphics = page.graphics;

        if (element.type == 'text') {
          final text = element.text;
          if (text == null || text.isEmpty) continue;

          final state = graphics.save();

          try {
            // Ruota il testo intorno al centro del suo riquadro.
            graphics.translateTransform(
              element.x + element.width / 2,
              element.y + element.height / 2,
            );

            graphics.rotateTransform(element.rotation);

            graphics.drawString(
              text,
              PdfStandardFont(
                PdfFontFamily.helvetica,
                element.fontSize,
              ),
              brush: PdfSolidBrush(PdfColor(25, 25, 25)),
              bounds: Rect.fromLTWH(
                -element.width / 2,
                -element.height / 2,
                element.width,
                element.height,
              ),
              format: PdfStringFormat(
                alignment: PdfTextAlignment.left,
                lineAlignment: PdfVerticalAlignment.top,
                wordWrap: PdfWordWrapType.word,
              ),
            );
          } finally {
            graphics.restore(state);
          }
        } else if (element.type == 'signature') {
          final image = element.image;
          if (image == null || image.isEmpty) continue;

          final state = graphics.save();

          try {
            graphics.translateTransform(
              element.x + element.width / 2,
              element.y + element.height / 2,
            );

            graphics.rotateTransform(element.rotation);

            graphics.drawImage(
              PdfBitmap(image),
              Rect.fromLTWH(
                -element.width / 2,
                -element.height / 2,
                element.width,
                element.height,
              ),
            );
          } finally {
            graphics.restore(state);
          }
        }
      }

      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }

}

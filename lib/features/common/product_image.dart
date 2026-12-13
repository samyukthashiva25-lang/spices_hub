import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Renders a product image from an http(s) URL or an inline `data:` URI.
/// Malformed base64, broken URLs and empty values fall back to a neutral
/// placeholder instead of throwing during build.
class ProductImage extends StatefulWidget {
  final String? source;
  final BoxFit fit;
  final double iconSize;

  const ProductImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.iconSize = 32,
  });

  @override
  State<ProductImage> createState() => _ProductImageState();
}

class _ProductImageState extends State<ProductImage> {
  Uint8List? _inlineBytes;
  bool _inlineFailed = false;

  @override
  void initState() {
    super.initState();
    _decodeInline();
  }

  @override
  void didUpdateWidget(covariant ProductImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _decodeInline();
  }

  void _decodeInline() {
    _inlineBytes = null;
    _inlineFailed = false;
    final src = widget.source?.trim() ?? '';
    if (!src.startsWith('data:')) return;
    try {
      _inlineBytes = UriData.parse(src).contentAsBytes();
    } catch (_) {
      // Some records store "data:image/png;base64,<payload>" with characters that
      // UriData rejects; try decoding the payload directly before giving up.
      try {
        final comma = src.indexOf(',');
        if (comma < 0) throw const FormatException('missing payload');
        _inlineBytes = base64Decode(base64.normalize(src.substring(comma + 1).trim()));
      } catch (_) {
        _inlineFailed = true;
      }
    }
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0xFFF5F5F5),
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: Colors.grey.shade400, size: widget.iconSize),
    );
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source?.trim() ?? '';

    if (_inlineBytes != null && !_inlineFailed) {
      return Image.memory(
        _inlineBytes!,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    }

    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Image.network(
        src,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => _placeholder(),
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _placeholder(),
      );
    }

    return _placeholder();
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/photo_service.dart';

/// Affiche une photo stockée dans le dossier privé de l'application,
/// puis bascule vers un asset embarqué si le fichier local n'existe pas.
class LocalPhoto extends StatefulWidget {
  const LocalPhoto({
    super.key,
    required this.fileName,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.assetPath,
  });

  final String fileName;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final String? assetPath;

  @override
  State<LocalPhoto> createState() => _LocalPhotoState();
}

class _LocalPhotoState extends State<LocalPhoto> {
  late Future<File?> _file = _resolve();

  Future<File?> _resolve() async {
    final file = await context.read<PhotoService>().fileFor(widget.fileName);
    if (await file.exists()) return file;
    return null;
  }

  @override
  void didUpdateWidget(covariant LocalPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileName != widget.fileName) {
      _file = _resolve();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget child = FutureBuilder<File?>(
      future: _file,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: widget.width,
            height: widget.height,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
          );
        }

        final file = snapshot.data;
        if (file != null) {
          return Image.file(
            file,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
            errorBuilder: (_, _, _) => _assetOrPlaceholder(context),
          );
        }

        return _assetOrPlaceholder(context);
      },
    );

    final radius = widget.borderRadius;
    if (radius != null) {
      child = ClipRRect(borderRadius: radius, child: child);
    }
    return child;
  }

  Widget _assetOrPlaceholder(BuildContext context) {
    if (widget.assetPath != null && widget.assetPath!.isNotEmpty) {
      return Image.asset(
        widget.assetPath!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        errorBuilder: (_, _, _) => _placeholder(context),
      );
    }
    return _placeholder(context);
  }

  Widget _placeholder(BuildContext context) {
    return Container(
      width: widget.width,
      height: widget.height,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        color: Theme.of(context).colorScheme.outline,
      ),
    );
  }
}

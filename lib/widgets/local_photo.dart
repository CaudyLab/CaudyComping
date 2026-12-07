import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/photo_service.dart';

/// Affiche une photo stockée dans le dossier privé de l'application.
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
  late Future<File> _file = _load();

  Future<File> _load() => context.read<PhotoService>().fileFor(widget.fileName);

  @override
  void didUpdateWidget(covariant LocalPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileName != widget.fileName) {
      _file = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget child = FutureBuilder<File>(
      future: _file,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return Image.file(
            snapshot.data!,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
          );
        }
        if (widget.assetPath != null) {
          return Image.asset(
            widget.assetPath!,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
          );
        }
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
      },
    );

    final radius = widget.borderRadius;
    if (radius != null) {
      child = ClipRRect(borderRadius: radius, child: child);
    }
    return child;
  }
}

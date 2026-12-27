import 'package:flutter/material.dart';

/// Enumerates strictly the eight approved PDF Karuvi tools.
enum PdfToolId {
  mergePdf,
  splitPdf,
  extractPages,
  removePages,
  reorderPages,
  rotatePages,
  imageToPdf,
  pdfToImage,
}

enum ToolCategory {
  organize('Organize PDF'),
  convert('Convert PDF');

  const ToolCategory(this.label);
  final String label;
}

class ToolDefinition {
  const ToolDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.category,
  });

  final PdfToolId id;
  final String title;
  final String description;
  final IconData icon;
  final ToolCategory category;
}

const List<ToolDefinition> kAllTools = [
  ToolDefinition(
    id: PdfToolId.mergePdf,
    title: 'Merge PDF',
    description: 'Combine multiple PDFs into one ordered file.',
    icon: Icons.merge_type_rounded,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.splitPdf,
    title: 'Split PDF',
    description: 'Split by page, custom ranges, or fixed groups.',
    icon: Icons.call_split_rounded,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.extractPages,
    title: 'Extract Pages',
    description: 'Save selected pages into a new PDF.',
    icon: Icons.file_copy_outlined,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.removePages,
    title: 'Remove Pages',
    description: 'Delete unwanted pages safely without altering the original.',
    icon: Icons.delete_sweep_outlined,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.reorderPages,
    title: 'Reorder Pages',
    description: 'Rearrange page sequence with drag and drop.',
    icon: Icons.swap_vert_rounded,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.rotatePages,
    title: 'Rotate Pages',
    description: 'Rotate pages 90°, 180°, or 270° losslessly.',
    icon: Icons.rotate_right_rounded,
    category: ToolCategory.organize,
  ),
  ToolDefinition(
    id: PdfToolId.imageToPdf,
    title: 'Image to PDF',
    description: 'Turn JPG, PNG, and WebP images into a PDF.',
    icon: Icons.picture_as_pdf_outlined,
    category: ToolCategory.convert,
  ),
  ToolDefinition(
    id: PdfToolId.pdfToImage,
    title: 'PDF to Image',
    description: 'Export PDF pages as PNG or JPEG images.',
    icon: Icons.photo_library_outlined,
    category: ToolCategory.convert,
  ),
];

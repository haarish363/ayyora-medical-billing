import 'package:flutter/material.dart';

/// Maps a tablet name to one of the pharmacy sales categories used on the
/// dashboard. The same rules exist on the API for invoice items.
String categoryForProduct(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'cillin|cycline|azithro|cefix|ceftri|amoxi|antibiotic|clav')
      .hasMatch(n)) {
    return 'Antibiotics';
  }
  if (RegExp(r'statin|olol|amlodi|telmis|losar|atenol|cardiac|nitro|metoprol')
      .hasMatch(n)) {
    return 'Cardiac';
  }
  if (RegExp(r'cetiriz|loratad|montelu|fexofen|allergy|antihist|levocetir')
      .hasMatch(n)) {
    return 'Allergy';
  }
  if (RegExp(r'vitamin|multivit|iron|calcium|b12|d3|zinc|folic|vit ')
      .hasMatch(n)) {
    return 'Vitamins';
  }
  if (RegExp(r'paracet|dolo|ibuprof|crocin|aspirin|aceclofen|pain|analg|diclofen|nimesulide')
      .hasMatch(n)) {
    return 'Pain Relief';
  }
  if (RegExp(r'pantop|omepraz|rantid|digene|antacid|gastro|domperid|ondans')
      .hasMatch(n)) {
    return 'Gastro';
  }
  return 'Others';
}

Color categoryColor(String category) {
  switch (category) {
    case 'Antibiotics':
      return const Color(0xFF3B82F6);
    case 'Cardiac':
      return const Color(0xFF7C3AED);
    case 'Allergy':
      return const Color(0xFF009688);
    case 'Vitamins':
      return const Color(0xFFF59E0B);
    case 'Pain Relief':
      return const Color(0xFFEC4899);
    case 'Gastro':
      return const Color(0xFF06B6D4);
    default:
      return const Color(0xFF94A3B8);
  }
}

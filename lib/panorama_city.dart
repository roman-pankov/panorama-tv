import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

Future<List<String>?> chooseCity(BuildContext context) async {
  String query = '';
  final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('Город для прогноза'),
              content: TextField(
                  autofocus: true,
                  maxLength: 80,
                  textInputAction: TextInputAction.search,
                  onChanged: (s) => query = s,
                  onSubmitted: (s) => Navigator.pop(ctx, s)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, query),
                    child: const Text('Найти'))
              ]));
  if (name == null || name.trim().isEmpty || !context.mounted) return null;
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 7);
  try {
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search',
        {'name': name.trim(), 'language': 'ru', 'count': '8'});
    final response = await (await http.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) throw const HttpException('Ошибка поиска');
    final json = jsonDecode(await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8)));
    final list = (json['results'] as List? ?? []).cast<Map<String, dynamic>>();
    if (!context.mounted) return null;
    if (list.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Город не найден')));
      return null;
    }
    return await showDialog<List<String>>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('Выбери город'), children: [
              for (final item in list)
                ListTile(
                    autofocus: item == list.first,
                    focusColor: Colors.blue.shade700,
                    title: Text([item['name'], item['admin1'], item['country']]
                        .whereType<String>()
                        .join(', ')),
                    onTap: () => Navigator.pop(ctx, <String>[
                          item['name'],
                          item['latitude'].toString(),
                          item['longitude'].toString()
                        ]))
            ]));
  } finally {
    http.close(force: true);
  }
}

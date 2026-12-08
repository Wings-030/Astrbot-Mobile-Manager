// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:flutter/services.dart';

import '../../data/management/live_core_management_repository.dart';

const _locales = ['zh-CN', 'en-US'];
final _translationKey = RegExp(
  r'^(?:features/config-metadata[.:/]|config-metadata[.:/]|\w+_group\.).+',
);

Object? configValueAt(Object? value, Iterable<String> path) {
  for (final key in path) {
    value = value is ConfigMap ? value[key] : null;
  }
  return value;
}

void setConfigValue(ConfigMap values, List<String> path, Object? value) {
  var target = values;
  for (final key in path.take(path.length - 1)) {
    final child = target[key];
    if (child is ConfigMap) {
      target = child;
    } else {
      final next = <String, dynamic>{};
      target[key] = next;
      target = next;
    }
  }
  target[path.last] = value;
}

class ConfigText {
  const ConfigText(this.catalogs, this.plugin, this.locale);

  final Map<String, ConfigMap> catalogs;
  final ConfigMap plugin;
  final String locale;

  static Future<Map<String, ConfigMap>> load(AssetBundle bundle) async =>
      Map.fromEntries(
        await Future.wait(
          _locales.map((locale) async {
            final json = await bundle.loadString(
              'assets/config_metadata/$locale.json',
            );
            return MapEntry(locale, managementObject(jsonDecode(json)));
          }),
        ),
      );

  Object? _core(Object? value, String locale) {
    if (value is! String) return value;
    final normalized = value.replaceFirst(
      RegExp(r'^(?:features/)?config-metadata[.:/]'),
      '',
    );
    return configValueAt(catalogs[locale], normalized.split('.'));
  }

  T? _resolve<T>(
    List<String> path,
    String attribute,
    Object? raw,
    String language,
  ) {
    final pluginValue = configValueAt(plugin[language], [
      'config',
      ...path.expand((key) => key.split('.')),
      attribute,
    ]);
    for (final value in [pluginValue, _core(raw, language)]) {
      if (value is T && (value is! String || value.trim().isNotEmpty)) {
        return value;
      }
    }
    return null;
  }

  String? text(List<String> path, String attribute, Object? raw) {
    final translated = _resolve<String>(path, attribute, raw, locale);
    if (translated != null) return translated;
    if (managementText(raw) case final literal?
        when !_translationKey.hasMatch(literal)) {
      return literal;
    }
    return _resolve<String>(
      path,
      attribute,
      raw,
      _locales.firstWhere((language) => language != locale),
    );
  }

  String option(
    ConfigField field,
    String attribute,
    int index, {
    String fallback = '',
  }) {
    final raw = field.metadata[attribute];
    final values = _resolve<List>(field.path, attribute, raw, locale);
    final schemaLabels = _core(raw, locale);
    for (final candidate in [values, schemaLabels]) {
      if (candidate is List && index < candidate.length) {
        final label = managementText(candidate[index]);
        if (label != null) {
          return managementText(_core(label, locale)) ??
              (_translationKey.hasMatch(label) ? fallback : label);
        }
      }
    }
    return fallback;
  }

  bool matches(ConfigField field, String query) {
    if (query.isEmpty) return true;
    final metadata = field.metadata;
    final parts = [
      field.path.join('.'),
      ...field.parents,
      for (final attribute in [
        'description',
        'name',
        'hint',
        'labels',
        'subtitles',
      ]) ...[
        metadata[attribute],
        for (final language in _locales)
          _resolve<Object>(
            field.path,
            attribute,
            metadata[attribute],
            language,
          ),
      ],
      metadata['options'],
    ];
    return parts.whereType<Object>().join(' ').toLowerCase().contains(query);
  }
}

typedef ConfigField = ({
  List<String> path,
  List<String> parents,
  ConfigMap metadata,
  Object? value,
  bool advanced,
});

typedef ConfigSection = ({
  String id,
  String? title,
  String? hint,
  List<ConfigField> fields,
});

bool _visible(ConfigMap metadata, ConfigMap scope) =>
    metadata['invisible'] != true &&
    metadata['hidden'] != true &&
    managementOptional(metadata['condition']).entries.every(
      (entry) => configValueAt(scope, entry.key.split('.')) == entry.value,
    );

bool _advanced(ConfigMap metadata) =>
    metadata['collapsed'] == true || metadata['advanced'] == true;

List<ConfigSection> configSections(
  ConfigMap draft,
  ConfigMap schema,
  ConfigText strings, {
  required bool Function(List<String>, ConfigMap, Object?) canExpand,
}) {
  Iterable<ConfigField> fields(
    ConfigMap values,
    ConfigMap schema,
    List<String> parent,
    List<String> parents, {
    required bool advanced,
    required bool selectors,
    required bool includeUnknown,
    bool readOnly = false,
  }) sync* {
    for (final key in {...schema.keys, if (includeUnknown) ...values.keys}) {
      final meta = managementOptional(schema[key]);
      if (key == 'logo_token' || !_visible(meta, values)) continue;
      final path = [
        ...parent,
        ...(selectors ? key.split('.') : [key]),
      ];
      final value = configValueAt(values, path.skip(parent.length));
      final children = managementOptional(meta['items']);
      final locked =
          readOnly || meta['readonly'] == true || meta['read_only'] == true;
      final folded = advanced || _advanced(meta);
      if (!locked &&
          canExpand(path, meta, value) &&
          (value is ConfigMap || value == null && meta['type'] == 'object')) {
        final name =
            strings.text(path, 'description', meta['description']) ?? path.last;
        yield* fields(
          managementOptional(value),
          children,
          path,
          [...parents, name],
          advanced: folded,
          selectors: selectors,
          includeUnknown: includeUnknown,
        );
      } else {
        yield (
          path: path,
          parents: parents,
          value: value,
          advanced: folded,
          metadata: locked ? {...meta, 'readonly': true} : meta,
        );
      }
    }
  }

  final groups = schema.entries.where(
    (entry) => managementOptional(entry.value)['metadata'] is ConfigMap,
  );
  if (groups.isEmpty) {
    return [
      (
        id: '',
        title: null,
        hint: null,
        fields: fields(
          draft,
          schema,
          const [],
          const [],
          advanced: false,
          selectors: false,
          includeUnknown: true,
        ).toList(),
      ),
    ];
  }

  final sections = <ConfigSection>[];
  for (final group in groups) {
    final groupMeta = managementOptional(group.value);
    if (!_visible(groupMeta, draft)) continue;
    final groupTitle =
        strings.text([group.key], 'name', groupMeta['name']) ?? group.key;
    for (final entry in managementOptional(groupMeta['metadata']).entries) {
      final section = managementOptional(entry.value);
      if (!_visible(section, draft)) continue;
      final path = [group.key, entry.key];
      final title =
          strings.text(path, 'description', section['description']) ??
          entry.key;
      final items = managementOptional(section['items']);
      final sectionFields = items.isEmpty
          ? <String, dynamic>{
              if (draft.containsKey(entry.key)) entry.key: section,
            }
          : items;
      sections.add((
        id: path.join('.'),
        title: groupTitle == title ? title : '$groupTitle · $title',
        hint: strings.text(path, 'hint', section['hint']),
        fields: fields(
          draft,
          sectionFields,
          const [],
          const [],
          advanced: _advanced(groupMeta) || _advanced(section),
          selectors: true,
          includeUnknown: false,
          readOnly: section['readonly'] == true || section['read_only'] == true,
        ).toList(),
      ));
    }
  }
  return sections;
}

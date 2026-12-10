// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_sdk.dart';
import 'live_core_management_repository.dart';

typedef ProfileChoice = ({String id, String name});
typedef ProfileModelChoice = ({String id, String name, String? model});
typedef ProfileModelDraft = ({String primary, List<String>? fallbacks});

enum ProfileModelSchema { builtIn, legacy, unsupported }

class ProfileModels {
  const ProfileModels({
    required this.schema,
    required this.primary,
    this.fallbacks,
    this.modelNames = const {},
  });

  factory ProfileModels.fromConfig(ConfigMap config) {
    final agent = managementOptional(config['agent']);
    if (agent['runtime'] == 'astrbot') {
      final settings = managementOptional(agent['config']);
      final model = managementOptional(settings['model']);
      final primary = model['provider_id'];
      final fallbacks = model['fallback_provider_ids'];
      if ((agent['config'] == null || agent['config'] is ConfigMap) &&
          (settings['model'] == null || settings['model'] is ConfigMap) &&
          (primary == null || primary is String) &&
          (fallbacks == null ||
              fallbacks is List && fallbacks.every((item) => item is String))) {
        return ProfileModels(
          schema: ProfileModelSchema.builtIn,
          primary: primary as String? ?? '',
          fallbacks: List.unmodifiable(
            (fallbacks as List?)?.cast<String>() ?? [],
          ),
        );
      }
    } else if (agent['runtime'] == null) {
      final legacy = managementOptional(config['provider_settings']);
      if (legacy['default_provider_id'] case final String primary) {
        return ProfileModels(
          schema: ProfileModelSchema.legacy,
          primary: primary,
        );
      }
    }
    return const ProfileModels(
      schema: ProfileModelSchema.unsupported,
      primary: '',
    );
  }

  final ProfileModelSchema schema;
  final String primary;
  final List<String>? fallbacks;
  final Map<String, String> modelNames;

  bool get editable => schema != ProfileModelSchema.unsupported;

  String displayName(String id) => modelNames[id] ?? id;
}

class ProfileModelsConflict implements Exception {
  const ProfileModelsConflict();
}

class ProfileModelUnavailable implements Exception {
  const ProfileModelUnavailable();
}

abstract interface class ProfileModelsRepository {
  Future<List<ProfileChoice>> profiles();
  Future<ProfileModels> read(String id, {bool includeModelNames = true});
  Future<List<ProfileModelChoice>> choices();
  Future<void> save(String id, ProfileModels original, ProfileModelDraft draft);
}

class LiveProfileModelsRepository implements ProfileModelsRepository {
  const LiveProfileModelsRepository(this._core);

  final LiveCoreManagementRepository _core;

  @override
  Future<List<ProfileChoice>> profiles() async => [
    for (final profile in await _core.profiles())
      if (managementText(profile['id']) case final id?)
        (id: id, name: managementText(profile['name']) ?? id),
  ];

  @override
  Future<ProfileModels> read(String id, {bool includeModelNames = true}) async {
    final profile = ProfileModels.fromConfig((await _core.profile(id)).values);
    if (!includeModelNames ||
        !profile.editable ||
        (profile.primary.isEmpty && (profile.fallbacks?.isEmpty ?? true))) {
      return profile;
    }

    try {
      final models = await choices();
      return ProfileModels(
        schema: profile.schema,
        primary: profile.primary,
        fallbacks: profile.fallbacks,
        modelNames: Map.unmodifiable({
          for (final model in models) model.id: model.name,
        }),
      );
    } on AstrBotApiException {
      return profile;
    }
  }

  @override
  Future<List<ProfileModelChoice>> choices() async {
    final seen = <String>{};
    return [
      for (final provider in await _core.providers(
        capability: 'chat_completion',
        enabled: true,
      ))
        if (provider['enable'] == true &&
            provider['provider_type'] == 'chat_completion' &&
            managementText(provider['id']) != null &&
            seen.add(provider['id'] as String))
          (
            id: provider['id'] as String,
            name:
                managementText(provider['display_name']) ??
                managementText(provider['model']) ??
                provider['id'] as String,
            model: managementText(provider['model']),
          ),
    ];
  }

  @override
  Future<void> save(
    String id,
    ProfileModels original,
    ProfileModelDraft draft,
  ) async {
    final changePrimary = draft.primary != original.primary;
    final changeFallbacks = !listEquals(draft.fallbacks, original.fallbacks);
    if (!changePrimary && !changeFallbacks) return;
    if (!original.editable ||
        changeFallbacks &&
            (original.fallbacks == null || draft.fallbacks == null)) {
      throw const AstrBotApiException(AstrBotApiProblem.unsupported);
    }

    final added = {
      if (changePrimary && draft.primary.isNotEmpty) draft.primary,
      if (changeFallbacks)
        ...draft.fallbacks!.where((id) => !original.fallbacks!.contains(id)),
    };
    if (added.isNotEmpty &&
        !(await choices())
            .map((model) => model.id)
            .toSet()
            .containsAll(added)) {
      throw const ProfileModelUnavailable();
    }

    // The profile endpoint replaces the entire document. Merge on a fresh read
    // and check only the fields this operation is changing.
    final latest = (await _core.profile(id)).values;
    final current = ProfileModels.fromConfig(latest);
    if (original.schema != current.schema ||
        changePrimary && original.primary != current.primary ||
        changeFallbacks && !listEquals(original.fallbacks, current.fallbacks)) {
      throw const ProfileModelsConflict();
    }
    if (current.schema == ProfileModelSchema.legacy) {
      await _core.writeConfig({
        ...latest,
        'provider_settings': {
          ...managementOptional(latest['provider_settings']),
          'default_provider_id': draft.primary,
        },
      }, id: id);
      return;
    }
    final agent = managementOptional(latest['agent']);
    final settings = managementOptional(agent['config']);
    await _core.writeConfig({
      ...latest,
      'agent': {
        ...agent,
        'config': {
          ...settings,
          'model': {
            ...managementOptional(settings['model']),
            if (changePrimary) 'provider_id': draft.primary,
            if (changeFallbacks) 'fallback_provider_ids': draft.fallbacks,
          },
        },
      },
    }, id: id);
  }
}

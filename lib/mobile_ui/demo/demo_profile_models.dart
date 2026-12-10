// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/management/profile_models.dart';
import 'demo_management.dart';

class DemoProfileModelsRepository implements ProfileModelsRepository {
  const DemoProfileModelsRepository(this._store);

  final DemoManagementStore _store;

  @override
  Future<List<ProfileChoice>> profiles() async => [
    for (final item in _store.items(ManagedKind.profile))
      (id: item.id.toString(), name: item.name),
  ];

  ManagedItem _profile(String id) {
    final item = _store.item(int.parse(id));
    if (item?.kind != ManagedKind.profile) {
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    }
    return item!;
  }

  @override
  Future<ProfileModels> read(String id, {bool includeModelNames = true}) async {
    final item = _profile(id);
    return ProfileModels(
      schema: ProfileModelSchema.builtIn,
      primary: item.field<String>('provider_id') ?? '',
      fallbacks: item.field<List<String>>('fallback_provider_ids') ?? const [],
      modelNames: {
        if (includeModelNames)
          for (final provider in _store.items(ManagedKind.provider))
            provider.id.toString():
                provider.field<String>('model') ?? provider.name,
      },
    );
  }

  @override
  Future<List<ProfileModelChoice>> choices() async => [
    for (final item in _store.items(ManagedKind.provider))
      if (item.enabled &&
          !item.failed &&
          const {'对话', '视觉'}.contains(item.values['type']))
        (
          id: item.id.toString(),
          name: item.field<String>('model') ?? item.name,
          model: item.name,
        ),
  ];

  @override
  Future<void> save(
    String id,
    ProfileModels original,
    ProfileModelDraft draft,
  ) async {
    final current = await read(id, includeModelNames: false);
    if (original.primary != current.primary ||
        !listEquals(original.fallbacks, current.fallbacks)) {
      throw const ProfileModelsConflict();
    }
    final item = _profile(id);
    if (_store.save(ManagedKind.profile, item.id, {
          ...item.values,
          'provider_id': draft.primary,
          'fallback_provider_ids': List<String>.unmodifiable(
            draft.fallbacks ?? [],
          ),
        }) ==
        null) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'demo_schedule.dart';

enum ManagedKind {
  platform('消息平台', '平台'),
  provider('模型提供商', '提供商'),
  source('模型源', '模型源'),
  profile('实例配置', '配置'),
  route('会话映射', '映射'),
  rule('会话规则', '规则'),
  group('会话分组', '分组'),
  persona('人格', '人格'),
  folder('人格文件夹', '文件夹'),
  agent('子代理', '子代理'),
  knowledge('知识库', '知识库'),
  alkaidCollection('Alkaid 知识库样例', '集合'),
  job('计划任务', '任务'),
  plugin('已安装插件', '插件'),
  marketSource('市场源', '市场源'),
  command('命令', '命令'),
  tool('工具', '工具'),
  mcp('MCP', 'MCP 服务'),
  skill('Skills', 'Skill'),
  template('文转图', '模板');

  const ManagedKind(this.title, this.item);
  final String title;
  final String item;
}

enum ManagedFieldType {
  text,
  paragraph,
  number,
  toggle,
  choice,
  list,
  object,
  reference,
}

class ManagedField {
  const ManagedField(
    this.key,
    this.label, {
    this.type = ManagedFieldType.text,
    this.mandatory = false,
    this.initial,
    this.options = const [],
    this.fields = const [],
    this.reference,
    this.min,
  });

  final String key;
  final String label;
  final ManagedFieldType type;
  final bool mandatory;
  final Object? initial;
  final List<String> options;
  final List<ManagedField> fields;
  final ManagedKind? reference;
  final num? min;

  Object? get defaultValue => switch (type) {
    ManagedFieldType.object => managedDefaults(fields),
    ManagedFieldType.choice => initial ?? options.first,
    ManagedFieldType.toggle => initial ?? false,
    ManagedFieldType.list => initial ?? const <String>[],
    _ => initial,
  };
}

Map<String, Object?> managedDefaults(List<ManagedField> fields) => {
  for (final field in fields) field.key: field.defaultValue,
};

const platformTypes = ['Telegram', '微信', 'Discord', 'Webhook'];
const providerTypes = ['对话', '向量', '重排', '视觉'];
const demoSessions = ['每周资讯整理', '旅行清单', '插件配置笔记'];
const demoRecipients = ['资料群', '演示用户'];
const demoSenders = ['小林', '阿星', '我'];
const permissionOptions = ['所有成员', '管理员'];
const demoLogLevels = ['DEBUG', 'INFO', 'WARN', 'ERROR'];
const demoModels = [
  'chat-demo',
  'embedding-demo',
  'rerank-demo',
  'vision-demo',
];
const _permission = ManagedField(
  'permission',
  '权限',
  type: ManagedFieldType.choice,
  options: permissionOptions,
);
const _name = ManagedField('name', '名称', mandatory: true);
const _description = ManagedField(
  'description',
  '说明',
  type: ManagedFieldType.paragraph,
);

List<ManagedField> managedFields(ManagedKind kind) => [
  _name,
  ...switch (kind) {
    ManagedKind.platform => const [
      ManagedField(
        'type',
        '平台类型',
        type: ManagedFieldType.choice,
        options: platformTypes,
      ),
      ManagedField('account', '样例账号', mandatory: true, initial: 'demo-bot'),
      ManagedField(
        'advanced',
        '连接选项',
        type: ManagedFieldType.object,
        fields: [
          ManagedField(
            'timeout',
            '超时（秒）',
            type: ManagedFieldType.number,
            initial: 20,
            min: 1,
          ),
          ManagedField(
            'mentions',
            '仅响应提及',
            type: ManagedFieldType.toggle,
            initial: true,
          ),
        ],
      ),
    ],
    ManagedKind.provider => const [
      ManagedField(
        'type',
        '模型类型',
        type: ManagedFieldType.choice,
        options: providerTypes,
      ),
      ManagedField(
        'source',
        '模型源',
        type: ManagedFieldType.reference,
        reference: ManagedKind.source,
      ),
      ManagedField('model', '模型名称', mandatory: true, initial: 'chat-demo'),
      ManagedField(
        'settings',
        '请求选项',
        type: ManagedFieldType.object,
        fields: [
          ManagedField(
            'timeout',
            '超时（秒）',
            type: ManagedFieldType.number,
            initial: 30,
            min: 1,
          ),
          ManagedField(
            'stream',
            '流式输出',
            type: ManagedFieldType.toggle,
            initial: true,
          ),
        ],
      ),
    ],
    ManagedKind.source => const [
      ManagedField(
        'endpoint',
        '服务地址',
        mandatory: true,
        initial: 'https://models.example.invalid/v1',
      ),
      ManagedField(
        'type',
        '接口类型',
        type: ManagedFieldType.choice,
        options: ['OpenAI 兼容', '本地服务'],
      ),
    ],
    ManagedKind.profile => const [
      ManagedField('system', '系统提示词', type: ManagedFieldType.paragraph),
      ManagedField(
        'settings',
        '会话设置',
        type: ManagedFieldType.object,
        fields: [
          ManagedField(
            'temperature',
            '温度',
            type: ManagedFieldType.number,
            initial: 0.7,
            min: 0,
          ),
          ManagedField(
            'history',
            '保留历史消息',
            type: ManagedFieldType.toggle,
            initial: true,
          ),
          ManagedField(
            'prefixes',
            '唤醒前缀',
            type: ManagedFieldType.list,
            initial: ['@AstrBot'],
          ),
        ],
      ),
    ],
    ManagedKind.route => const [
      ManagedField(
        'session',
        '会话',
        type: ManagedFieldType.choice,
        options: demoSessions,
      ),
      ManagedField(
        'profile',
        '生效配置',
        type: ManagedFieldType.reference,
        reference: ManagedKind.profile,
        mandatory: true,
      ),
    ],
    ManagedKind.rule => const [
      ManagedField(
        'sender',
        '发送者',
        type: ManagedFieldType.choice,
        options: demoSenders,
      ),
      ManagedField(
        'group',
        '会话分组',
        type: ManagedFieldType.reference,
        reference: ManagedKind.group,
      ),
      ManagedField(
        'profile',
        '覆盖配置',
        type: ManagedFieldType.reference,
        reference: ManagedKind.profile,
        mandatory: true,
      ),
    ],
    ManagedKind.group => const [
      ManagedField(
        'sessions',
        '会话',
        type: ManagedFieldType.list,
        initial: ['每周资讯整理'],
      ),
    ],
    ManagedKind.persona => const [
      ManagedField(
        'folder',
        '文件夹',
        type: ManagedFieldType.reference,
        reference: ManagedKind.folder,
      ),
      ManagedField(
        'prompt',
        '提示词',
        type: ManagedFieldType.paragraph,
        initial: '使用简洁、清晰的中文回复。',
        mandatory: true,
      ),
    ],
    ManagedKind.agent => const [
      ManagedField(
        'runtime',
        '运行时',
        type: ManagedFieldType.choice,
        options: ['AstrBot', '本地工作流'],
      ),
      ManagedField(
        'instructions',
        '代理指令',
        type: ManagedFieldType.paragraph,
        mandatory: true,
        initial: '整理样例资料并汇报结果。',
      ),
      ManagedField(
        'tools',
        '工具',
        type: ManagedFieldType.list,
        initial: ['资料检索'],
      ),
    ],
    ManagedKind.knowledge => const [
      _description,
      ManagedField(
        'embedding',
        '嵌入模型',
        type: ManagedFieldType.choice,
        options: ['向量模型', '本地向量模型'],
      ),
      ManagedField(
        'chunkSize',
        '分块长度',
        type: ManagedFieldType.number,
        initial: 240,
        min: 32,
        mandatory: true,
      ),
    ],
    ManagedKind.job => const [
      ManagedField(
        'schedule',
        'Cron 表达式',
        mandatory: true,
        initial: '0 9 * * 1',
      ),
      ManagedField(
        'recipient',
        '接收方',
        type: ManagedFieldType.choice,
        options: demoRecipients,
      ),
      ManagedField(
        'message',
        '任务内容',
        type: ManagedFieldType.paragraph,
        mandatory: true,
        initial: '整理本周待办。',
      ),
    ],
    ManagedKind.plugin => const [
      ManagedField(
        'logLevel',
        '日志级别',
        type: ManagedFieldType.choice,
        options: demoLogLevels,
        initial: 'INFO',
      ),
      ManagedField(
        'notify',
        '启用样例通知',
        type: ManagedFieldType.toggle,
        initial: true,
      ),
      ManagedField(
        'filters',
        '触发词',
        type: ManagedFieldType.list,
        initial: ['检查'],
      ),
    ],
    ManagedKind.marketSource => const [
      ManagedField(
        'endpoint',
        '索引地址',
        mandatory: true,
        initial: 'https://market.example.invalid/index.json',
      ),
      ManagedField(
        'catalog',
        '样例目录',
        type: ManagedFieldType.choice,
        options: ['全部', '生产力', '资讯'],
      ),
    ],
    ManagedKind.command => const [
      ManagedField('trigger', '触发文本', mandatory: true, initial: '/help'),
      _permission,
    ],
    ManagedKind.tool => const [_description, _permission],
    ManagedKind.mcp => const [
      ManagedField(
        'transport',
        '传输方式',
        type: ManagedFieldType.choice,
        options: ['Streamable HTTP', 'SSE', 'stdio'],
      ),
      ManagedField(
        'endpoint',
        '样例地址或命令',
        mandatory: true,
        initial: 'https://mcp.example.invalid/demo',
      ),
      ManagedField(
        'headers',
        '请求选项',
        type: ManagedFieldType.object,
        fields: [
          ManagedField(
            'timeout',
            '超时（秒）',
            type: ManagedFieldType.number,
            initial: 15,
            min: 1,
          ),
          ManagedField('arguments', '参数', type: ManagedFieldType.list),
        ],
      ),
    ],
    ManagedKind.skill => const [
      _description,
      ManagedField(
        'file',
        'SKILL.md',
        type: ManagedFieldType.paragraph,
        mandatory: true,
        initial: '# 样例 Skill\n整理离线样例。',
      ),
    ],
    ManagedKind.template => const [
      _description,
      ManagedField(
        'body',
        '模板内容',
        type: ManagedFieldType.paragraph,
        mandatory: true,
        initial: '<article>{{text}}</article>',
      ),
    ],
    ManagedKind.folder || ManagedKind.alkaidCollection => const [],
  },
];

String? validateManagedField(ManagedField field, Object? value) {
  if (field.mandatory &&
      (value == null || value is String && value.trim().isEmpty)) {
    return '请输入或选择${field.label}';
  }
  if (field.type == ManagedFieldType.number && value != null && value != '') {
    final number = num.tryParse(value.toString());
    if (number == null || !number.isFinite) return '请输入有效数字';
    if (field.min case final minimum? when number < minimum) {
      return '最小值为 $minimum';
    }
  }
  if (field.key == 'schedule' &&
      value is String &&
      DemoSchedule.parse(value) == null) {
    return '请输入有效的 5 段 Cron 表达式';
  }
  return null;
}

String? firstManagedError(
  List<ManagedField> fields,
  Map<String, Object?> values,
) {
  for (final field in fields) {
    final value = values[field.key];
    if (field.type == ManagedFieldType.object) {
      if (value is! Map<String, Object?>) return '请填写${field.label}';
      final error = firstManagedError(field.fields, value);
      if (error != null) return error;
    } else if (validateManagedField(field, value) case final error?) {
      return '${field.label} · $error';
    }
  }
  return null;
}

bool isDemoUrl(String? value) {
  final uri = Uri.tryParse(value ?? '');
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

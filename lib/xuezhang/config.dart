/// 学长云定制版集中配置
/// 所有可调参数统一放在这里，后期修改域名、流量阈值、更新周期只需改此文件。
class XuezhangConfig {
  XuezhangConfig._();

  /// 品牌主名称
  static const String brandName = '学长云';

  /// 品牌副标题（页面底部小字展示）
  static const String brandSubtitle = 'FlClash - 学长云定制版';

  /// 品牌 Logo 资源路径（左上角徽章与登录页共用）
  static const String brandLogoAsset = 'assets/images/xuezhang_logo.jpg';

  /// 客服引导文案
  static const String supportNotice = '遇到问题请联系学长微信客服';

  /// 支付页客服引导文案
  static const String paymentSupportNotice = '遇到支付问题请联系学长微信客服';

  /// XBoard 登录与订阅接口域名列表（按顺序自动兜底切换）
  /// 主域名已做国内备案，后期可随时追加备用域名
  static const List<String> apiBaseUrls = <String>[
    'https://xb1.xuezhang.site',
  ];

  /// 大于等于该阈值（单位：GB）的套餐自动识别为「不限流量」，不展示已用/总流量
  /// 低于该阈值的限时限量套餐正常展示已用流量与总流量
  static const int unlimitedTrafficThresholdGb = 1000;

  /// 换算后的字节阈值（按 1024^3 计算）
  static int get unlimitedTrafficThresholdBytes =>
      unlimitedTrafficThresholdGb * 1024 * 1024 * 1024;

  /// 默认定时自动更新订阅间隔：每 12 小时
  static const Duration autoSyncInterval = Duration(hours: 12);

  /// 软件运行期间后台自动测试线路延迟间隔：每 60 分钟
  static const Duration autoDelayTestInterval = Duration(minutes: 60);

  /// 启动 / 点击连接时静默检测后台节点变化的最小间隔（防止短时间重复请求）
  static const Duration nodeChangeCheckCooldown = Duration(minutes: 5);

  /// 主策略组名称匹配优先级（匹配不到时取第一个可选策略组）
  static const List<String> mainGroupKeywords = <String>[
    '学长云',
    '节点选择',
    'Proxy',
    'PROXY',
    'Select',
  ];

  /// 自动选择节点/策略组名称匹配关键词
  static const List<String> autoSelectKeywords = <String>[
    '自动选择',
    '自动',
    'Auto',
    'auto',
  ];

  /// 默认导入到本地 FlClash 的配置名称
  static const String defaultProfileLabel = '学长云';

  /// 连续点击底部版本小字进入原版 FlClash 专家模式的次数（方便售后排障）
  static const int expertModeTapCount = 5;

  /// 请求订阅时使用的标准 User-Agent（确保 XBoard 正确下发 Clash/Mihomo 配置）
  static const String subscriptionUserAgent = 'FlClash/v0.9.6';
}

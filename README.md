# LCCertBadge — LiveContainer 签名倒计时徽标（中文）

装进 LiveContainer 本体的宿主插件：在 LC 界面右下角显示一个中文小徽标，
实时显示当前证书还剩几天。到期时间直接读 LC 自己的描述文件
（embedded.mobileprovision），是真实值，续期后自动变，不用手动设置。
点徽标展开详情（到期日期、已用百分比），再点收起。

## 怎么装进 LiveContainer

1. dylib 存到手机「文件」。
2. LC → Tweaks（模块）→ 全局根目录 → 导入模块 → 选这个 dylib → 点签名。
3. LC 设置里连点底部版本号 5 次 → 开发者设置 → 打开
   「Load Tweaks to LiveContainer Itself」。
4. 把 LC 上滑彻底杀掉重开，右下角出现「签名剩 X 天」徽标就是成功。

## 注意

- 徽标颜色：绿 >3 天，黄 2–3 天，橙 1 天，红 不足 1 天/已过期。
- LC 起不来时，去「文件」App 里删掉 Tweaks 文件夹里的 LCCertBadge.dylib 恢复。
- 插件只读描述文件显示天数，不联网、不改任何数据。

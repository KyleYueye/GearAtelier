<div align="center">
  <img src="docs/compass.png" width="76" height="76" alt="">
  <h1>星盘配装 · Gear Atelier</h1>
  <p>《魔兽世界》配装助手</p>
  <p>试一套装备，看属性会怎么变，再决定把虚空核心用在哪个首领上。</p>
  <p>
    <a href="https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.3-retail/GearAtelier-0.7.3-Retail-12.1.7.zip"><strong>下载正式服 12.1.7</strong></a>
    &nbsp; · &nbsp;
    <a href="https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.3-ptr/GearAtelier-0.7.3-PTR-12.2.zip"><strong>下载测试服 12.2 PTR</strong></a>
  </p>
  <p><a href="#安装">安装</a>　·　<a href="#第一次配装">第一次配装</a>　·　<a href="https://github.com/KyleYueye/GearAtelier/releases">更新记录</a>　·　<a href="https://github.com/KyleYueye/GearAtelier/issues/new/choose">反馈问题</a></p>
</div>

![12.1.7 正式服 界面示意。左侧选装，中间预览角色和整套装备，右侧对比属性并查看虚空核心推荐。](docs/preview.png)

## 安装

| 你在玩哪个客户端？ | 下载 0.7.3 | 将 ZIP 里的 `GearAtelier` 文件夹放到 |
| --- | --- | --- |
| 正式服 12.1.7 | [正式版 ZIP](https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.3-retail/GearAtelier-0.7.3-Retail-12.1.7.zip) | `_retail_/Interface/AddOns/` |
| 测试服 12.2 PTR | [预发布版 ZIP](https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.3-ptr/GearAtelier-0.7.3-PTR-12.2.zip) | `_xptr_/Interface/AddOns/` |

退出游戏后安装，每个客户端只装一个版本。启动游戏，在插件列表启用 **星盘 · 配装助手**。输入 **`/ga`** 或左键点击小地图上的星盘即可打开，拖动图标可调整位置。

> 更新已有版本时，替换对应客户端的 `GearAtelier` 文件夹即可。方案按角色保存在游戏的 `WTF` 目录里，更新插件无需改动它。

## 第一次配装

1. **读取本季掉落。** 在副本外脱战并关闭冒险指南，输入 **`/ga refresh`**，或点击右上角的「更新赛季装备」。插件会自动读取副本和首领，无需逐个打开。再次点击按钮可以取消。扫描未完成时会保留上一次成功的结果，悬停按钮可查看原因。
2. **留一套做对照。** 首次打开时会读取身上装备。点击顶部的「复制方案」，给新方案起个名字，例如「暗影 · 四件套」，再选择方案专精。
3. **试换一件装备。** 左键点击角色旁的部位，在左侧选背包、地下城、团本或制造。选择装等后点击物品，右侧会显示属性变化。右键点击部位可恢复身上那件装备。
4. **看整套效果。** 从模型下方进入「职业套装」，五条进度标记对应五个套装部位。腰带、手腕、鞋和披风也能选择，只有套装部位计入两件套和四件套。

方案会自动保存。预览不会穿戴装备、消耗材料或使用虚空核心。「导入身上装备」会替换当前方案中的装备，想保留原方案时请先复制。

## 选装与装等

- 按方案专精筛选装备。切换方案专精时会移除明确不兼容的装备，可以撤销。尚未读到完整信息的装备会先保留。
- 地下城和团本装备可比较英雄、神话升级路线。若冒险指南给出的直掉装等高于常规上限，同一件装备会多一个直掉装等选项。第 2 赛季的 344 和第 3 赛季的 389 都属于这种情况。
- 属性预览以角色当前属性为基础，包含生效中的合剂、附魔和宝石加成。使用其他专精的记录时，按记录当时的状态估算。没有记录时只显示装备合计。

## 配装时常用的功能

| 想知道什么 | 在哪里看 |
| --- | --- |
| 换完装备，急速和精通会差多少？ | 看右侧「角色属性」，将鼠标移到属性行查看数值来源。支持主属性、耐力、急速、暴击、精通和全能。 |
| 火花装备该选哪张公函？ | 打开「制造」，切换纹章、品质和公函，对比副属性。可选美化会随配方变化，方案会检查全身两件美化上限。 |
| 核心留给哪个副本？ | 安装可选插件 [VoidCore · 虚空核心](https://github.com/KyleYueye/VoidCore)，从赛季掉落里选好目标后，点击右侧「虚空核心」查看来源和建议拾取专精。 |

上图中，乌拉特克在暗影拾取专精下还有 5 件可获取装备，其中 1 件是方案里的「剧毒狂怒之泉」，所以面板显示 **1 / 5，即 20%**。这个估算假设剩余装备等概率出现，不保证实际掉率或奖励装等，也不会替你切换拾取专精。

## 两个客户端有什么区别

- [正式服 12.1.7](https://github.com/KyleYueye/GearAtelier/releases/tag/v0.7.3-retail) 支持第 2 赛季装备和适用部位的晋升毒液石预览。换季后可重新扫描，缓存按赛季分开。第 2、3 赛季有专用装等、套装及制造数据。后续赛季若尚未适配升级表，可先查看冒险指南掉落，缺少链接的装备仅供浏览。
- [测试服 12.2 PTR](https://github.com/KyleYueye/GearAtelier/releases/tag/v0.7.3-ptr) 面向第 3 赛季，提供异闻装备和特殊团本装备的 380、389 两种预览。掉落和数值可能随测试服更新变化。

## 常见问题

<details>
<summary><strong>在游戏里找不到插件，或输入 /ga 没反应</strong></summary>

确认下载的是上方对应客户端的安装包。解压后应能直接找到 `Interface/AddOns/GearAtelier/GearAtelier.toc`。如果中间多了一层带版本号的目录，把里面的 `GearAtelier` 文件夹移到 `AddOns`。重新启动游戏，在脱战后输入 `/ga`，也可以使用完整命令 `/gearatelier`。

</details>

<details>
<summary><strong>为什么换了方案专精，面板却只显示装备合计？</strong></summary>

顶部的专精选择只影响方案。没有该专精的角色记录时，插件只能合计装备属性。脱战后点击右侧的「切至…」会实际切换角色专精，稍等几秒即可记录角色面板。

配装预估以当前面板或该专精上次记录的面板为基准。天赋、临时增益、套装特效和触发效果会影响结果，预估值不代表实战伤害或治疗量。

</details>

<details>
<summary><strong>掉落列表为空，或看不到虚空核心推荐</strong></summary>

先清空搜索框，确认部位和方案专精，再到副本外点击「更新赛季装备」。背包页只显示随身携带的装备，不读取银行。

配装和扫描可以独立使用。核心推荐还需要 VoidCore 的当季数据和角色记录。请从地下城、团本或有兑换物的职业套装中选择目标。若 VoidCore 的缓存已过期，可在副本外输入 `/vca refresh`。

</details>

---

[报告问题](https://github.com/KyleYueye/GearAtelier/issues/new/choose)时请注明客户端、插件版本、职业专精和复现步骤。装备问题请附物品名称或 ID，截图请遮住私人信息。

[正式服源码](https://github.com/KyleYueye/GearAtelier/tree/main)　·　[PTR 源码](https://github.com/KyleYueye/GearAtelier/tree/ptr)　·　[所有版本](https://github.com/KyleYueye/GearAtelier/releases)

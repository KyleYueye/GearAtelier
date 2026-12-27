# 星盘配装 · Gear Atelier

在《魔兽世界》里预览整套装备、比较角色属性，为不同专精保存配装方案。点击小地图上的星盘，或输入 `/pz` 打开。

当前分支为 12.2 PTR 预发布版。

## 下载

| 客户端 | 版本 | 安装包 |
| --- | --- | --- |
| 正式服 12.1.7 | [0.7.1 正式版](https://github.com/KyleYueye/GearAtelier/releases/tag/v0.7.1-retail) | [下载 Retail ZIP](https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.1-retail/GearAtelier-0.7.1-Retail-12.1.7.zip) |
| 测试服 12.2 | [0.7.0 预发布版](https://github.com/KyleYueye/GearAtelier/releases/tag/v0.7.0-ptr) | [下载 PTR ZIP](https://github.com/KyleYueye/GearAtelier/releases/download/v0.7.0-ptr/GearAtelier-0.7.0-PTR-12.2.zip) |

请下载表中的安装包。GitHub 自动生成的 Source code 压缩包会多一层目录。

## 安装与使用

1. 退出游戏，将 ZIP 内的 `GearAtelier` 文件夹解压到对应客户端的 `Interface/AddOns/` 下。
2. 确认文件路径为 `_retail_/Interface/AddOns/GearAtelier/GearAtelier.toc` 或 `_xptr_/Interface/AddOns/GearAtelier/GearAtelier.toc`，进入游戏后启用「星盘 · 配装助手」。
3. 在副本外脱战并关闭冒险指南，点击顶部的「更新赛季装备」。扫描完成后，掉落数据会保存在当前角色下。再次点击可取消扫描。
4. 点选模型周围的部位，从左侧挑选背包装备、地下城与团本掉落或制造装备。职业套装入口在角色模型下方。
5. 在顶部新建、复制或切换方案。配装调整自动保存，预览不会替你更换身上的装备。

## 功能与版本差异

- **属性预览**　对比主属性、耐力、急速、暴击、精通和全能。预估值会受天赋和增益影响，切换到目标专精可以更新属性基准。
- **火花制造**　预览纹章、品质、公函和美化组合，检查全身美化数量上限。
- **虚空核心**　可选安装 [VoidCore](https://github.com/KyleYueye/VoidCore)。插件根据目标装备、拾取专精和已获取记录，估算不同来源的命中概率。
- **正式服**　支持第 2 赛季和第 3 赛季数据。切换赛季后点击「更新赛季装备」重新扫描。新赛季未配置升级表时，仍可查看手册掉落，装等以手册链接为准。
- **PTR**　保留 12.2 测试服快照，包含第 3 赛季的异闻装备及部分装备的 380 和 389 两个版本。此版本的扫描仅面向第 3 赛季。

正式服源码在 [main](https://github.com/KyleYueye/GearAtelier/tree/main)，测试服源码在 [ptr](https://github.com/KyleYueye/GearAtelier/tree/ptr)。两个版本分别使用各自客户端的角色存档。

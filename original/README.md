# gameplay_metadata.txt 分析与瞄准辅助工具包

## 1. 这份附件是什么

`gameplay_metadata.txt` 是一份 **Objective-C 运行时类结构转储**(ObjC runtime dump),内容来自 8 Ball Pool
(`com.miniclip.8ballpoolmult`,cocos2d-x + ObjC 混合),格式为:

```
===== 类名 super=父类 addr=类对象地址 =====
IVARS
  0x8000003f8 mTable : @"Table"
METHODS
  0x1000c27f0 tableProperties @16@0:8
```

- `IVARS` 段:ivar 名 + 偏移 + 类型编码(含 C++ 结构体展开)
- `METHODS` 段:方法实现地址 + selector + `@encode` 类型签名
- 共 **7 个类 / 1161 个方法 / 380 个 ivar**

| 类 | 父类 | ivar | 方法 | 作用 |
|---|---|---|---|---|
| GameManager | CCLayer | 179 | 677 | 回合状态机、瞄准事件队列、`mTable`/`mVisualCue` 持有者 |
| VisualCue | CCNode | 98 | 148 | 球杆、瞄准角、力量滑条、触摸输入、`aimAngleChangedCallback` |
| Table | CCLayer | 59 | 135 | 球集合、袋口、库边、摩擦参数、`getCueBall`/`getPositionForPocket:` |
| Ball | — | 22 | 54 | 单球物理:position/velocity/spin/mass/volume/number/classification/state |
| VisualCueBallControl | CCNode | 17 | 40 | 自由球(ball in hand)拖拽 |
| TableCushion | — | 4 | 19 | 库边线段与 `getAimPoint:` |
| TablePocket | — | 1 | 6 | 袋口→库边索引映射 |

## 2. 关键点:ivar 偏移带高位标记

dump 里的 `0x8000003f8`、`0x400000460`、`0xd000003fc` 并不是真实偏移。高位部分是 dumper 附加的
类型/对齐标记,**真实偏移 = 值 & 0x0FFFFFFF**:

```
0x8000003f8 -> 0x3f8   GameManager::mTable
0x800000500 -> 0x500   GameManager::mVisualCue
0xd000003fc -> 0x3fc   VisualCue::mPowerMode
0x8000003e0 -> 0x3e0   VisualCue::mTable
```

`parse_metadata.py` 已按此规则解析并生成 `offsets.h`。

## 3. 核心数据通路

```
GameManager(+0x430) -> Table
    Table(+0x498)  NSArray<Ball*>   全部球
    Table(+0x5d0)  MCRect           台面物理边界
    Table(+0x798)  NSMutableArray   TablePocket
    Table(+0x7a0)  NSArray          TableCushion
    Ball(+0x20)    BallPhysicsProperties
        +0x00 position.x(d)  +0x08 position.y(d)
        +0x10 velocity.x(d)  +0x18 velocity.y(d)
        +0x20 radius(d)
        +0x28 spin.x  +0x30 spin.y  +0x38 spin.z
        +0x40 mass    +0x48 volume
    Ball(+0xa8) classification(int)  Ball(+0xac) state(int)  Ball(+0xb0) number(uint)

GameManager(+0x500) -> VisualCue
    VisualCue(+0x3e0) mTable     (+0x3e8) mVisualGuide(C++)
    VisualCue(+0x3f0) mPower(MCNumber)
```

`MCNumber` 是 `{ double mValue; }`,即 8 字节;`{MCNumber,MCNumber}`/`CGPoint` 都是 16 字节 HFA,
在 arm64 上走 `d0/d1`,与两个 `double` 参数/返回值 ABI 完全一致 —— 所以可以直接按 double 调用。

## 4. 最省的实现路径(已封装)

不要在 C++ 层重写物理。用游戏自己的方法:

| 需求 | 做法 |
|---|---|
| 读台面 | `Table -balls` / `-getCueBall` + 上述 ivar 偏移 |
| 袋口坐标 | `Table -getPositionForPocket:`(返回 CGPoint) |
| 把方向换算成游戏角度 | `VisualCue -getAngleFromPoint:`(传幽灵球坐标,返回 MCNumber) |
| 写瞄准 | `VisualCue -setAimAngle:` |
| 写力量 | `VisualCue -setPower:` / `-simulateDragWithDistance:` |
| 出杆时机 | hook `-[VisualCue touchesEnded:withEvent:]`,在 `%orig` 前改角度 |

这条路线的价值:`getAngleFromPoint:` 让工具**不需要逆向角度零点、正负方向和单位**,几何结果直接
交给游戏自己换算。

## 5. 交付物

| 文件 | 说明 | 验证状态 |
|---|---|---|
| `parse_metadata.py` | 解析 dump → `meta.json` + `offsets.h` | 已在本机实际运行通过 |
| `offsets.h` | 生成的热点 ivar 偏移常量 | 已生成(见文件) |
| `aim_core.c/.h` | 纯 C 几何:幽灵球、切角、遮挡、袋口优选 | gcc 编译 0 warning |
| `test_aim_core.c` | 12 项断言(正对球、被挡、无解、遮挡函数) | **全部通过** |
| `aim.js` | Frida agent:recon / 连续吸附 / 松手修正 | `node --check` 通过;需 iOS 目标机实跑 |
| `tweak/` | Theos/Logos tweak + 悬浮开关 + plist 过滤 | 需 Theos + iOS SDK 编译 |

### aim.js 用法

```
frida -U -f com.miniclip.8ballpoolmult -l aim.js
> aim.recon()              // 打印全部球坐标/半径/袋口,先验证偏移是否正确
> aim.enable(true)
> aim.setConfig({power:0.7, snapContinuous:true})
```

### 编译 tweak

```
cd tweak && make package
# 产物 .deb 安装后注入 com.miniclip.8ballpoolmult
```

## 6. 未在本机验证的部分(需要真机)

- Frida 脚本的 `ObjC.chooseSync(GameManager)` 是否能在 5.7.3 上命中(若类名被后续版本混淆需换扫描方式)
- `getAngleFromPoint:` 的实际语义(是否以母球为原点、是否含 180° 偏移)—— 用 `aim.recon()` 对照
  画面上的预瞄线即可判定;若角度恒差固定值,在 `applyAim` 里加偏移即可
- `mPower` 的量程(0..1 还是 0..100):先 `setPower:` 一个值再读 `VisualCue(+0x3f0)` 反查
- 物理预测需要 `Table::_frictionProperties(+0x408)` 的 7 个系数才能算出精确落点/反弹;
  当前几何版只做"直线 + 幽灵球 + 遮挡",不含库边反弹与旋转(需要时按
  `_coefficientOfSlidingFriction/_coefficientOfRollingFriction/_coefficientOfSpinningFriction/
  _timeOfequilibriumFactor/_velocityReductionSlidingFactor/_velocityReductionRollingFactor/
  _deltaSpinFactor` 顺序读 7 个 double 即可)

## 7. 版本注意

布局与 `5.7.3` 绑定。游戏更新后必须重新 dump 并重跑 `parse_metadata.py`;凡是偏移变化,
所有 `#define *` 常量会自动同步,不用改逻辑。

// 自动生成: parse_metadata.py  (offset = raw & 0x0FFFFFFF)
#ifndef GAMEPLAY_OFFSETS_H
#define GAMEPLAY_OFFSETS_H

// 只导出本项目需要的热点 ivar;完整表见 meta.json

// ---- GameManager : CCLayer ----
#define GameManager_mTable 0x430ULL  // @"Table"
#define GameManager_aimAngleBackup 0x470ULL  // {MCNumber="mValue"d}
#define GameManager_mVisualCue 0x500ULL  // @"VisualCue"
#define GameManager_mVisualCueBallControl 0x518ULL  // @"VisualCueBallControl"
#define GameManager_mGameHUD 0x528ULL  // @"GameHUD"
#define GameManager_mStateManager 0x550ULL  // @"StateManager"
#define GameManager_mPlayer 0x558ULL  // @"PoolPlayer"
#define GameManager_mOpponent 0x560ULL  // @"PoolPlayer"
#define GameManager_mStartAim 0x59CULL  // B
#define GameManager_mGameMode 0x624ULL  // i
#define GameManager_mAimEventQueue 0x698ULL  // @"NSMutableArray"
#define GameManager_mHideGuidelinesMode 0x780ULL  // B

// ---- Table : CCLayer ----
#define Table_mTableProperties 0x3F8ULL  // @"<TableProperties>"
#define Table_mBallProperties 0x400ULL  // @"<BallProperties>"
#define Table_frictionProperties 0x408ULL  // {FrictionProperties="_coefficientOfSlidingFriction"{MCNumber
#define Table_mBalls 0x498ULL  // @"NSArray"
#define Table_mBallsPotted 0x4A0ULL  // @"NSMutableArray"
#define Table_mTableCollisionBounds 0x5D0ULL  // {MCRect="origin"{?="x"{MCNumber="mValue"d}"y"{MCNumber="mVal
#define Table_mVisualTableOrigin 0x618ULL  // {CGPoint="x"d"y"d}
#define Table_tablePockets 0x798ULL  // @"NSMutableArray"
#define Table_tableCushions 0x7A0ULL  // @"NSArray"

// ---- Ball : None ----
#define Ball_visualBall 0x018ULL  // @"ProjectedSphere"
#define Ball_physicsProperties 0x020ULL  // {BallPhysicsProperties="position"{?="x"{MCNumber="mValue"d}"
#define Ball_classification 0x0A8ULL  // i
#define Ball_state 0x0ACULL  // i
#define Ball_number 0x0B0ULL  // I

// ---- VisualCue : CCNode ----
#define VisualCue_mTable 0x3E0ULL  // @"Table"
#define VisualCue_mVisualGuide 0x3E8ULL  // ^v
#define VisualCue_mPower 0x3F0ULL  // {MCNumber="mValue"d}
#define VisualCue_aimEnabled 0x405ULL  // B
#define VisualCue_mPowerSliderVisible 0x460ULL  // B
#define VisualCue_mControlMode 0x4A8ULL  // i

// ---- VisualCueBallControl : CCNode ----
#define VisualCueBallControl_mTable 0x3E0ULL  // @"Table"
#define VisualCueBallControl_mBall 0x3E8ULL  // @"Ball"
#define VisualCueBallControl_mEnabled 0x3F4ULL  // B
#define VisualCueBallControl_mInputActive 0x3F5ULL  // B

// ---- TablePocket : None ----
#define TablePocket_cushionIndexVector 0x008ULL  // {vector<short, std::allocator<short>>="__begin_"^s"__end_"^s

// ---- TableCushion : None ----
#define TableCushion_cushionSide 0x008ULL  // i
#define TableCushion_cushionLines 0x010ULL  // {vector<std::pair<short, short>, std::allocator<std::pair<sh
#define TableCushion_cushionActive 0x030ULL  // B

#endif

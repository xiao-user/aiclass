/// 练习功能的公开接口：其他功能（图谱、首页）只能通过这个文件使用练习模块。
library;

export 'presentation/next_step.dart' show NextStep, nextStepProvider;
export 'presentation/start_practice.dart'
    show startKpPractice, startSkillPractice;
export 'presentation/widgets/hub_blocks.dart' show NextStepBlock;

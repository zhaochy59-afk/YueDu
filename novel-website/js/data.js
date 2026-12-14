// 小说数据库 - 涵盖玄幻、武侠、现实、军事、历史、游戏六大类型
// cover: [起始色, 结束色] 用于生成 CSS 渐变封面
const NOVELS = [
    // ===== 玄幻 =====
    { id: 1, title: "斗破苍穹", author: "天蚕土豆", category: "玄幻", wordCount: 5320000, cover: ["#667eea", "#764ba2"], desc: "三十年河东，三十年河西，莫欺少年穷。萧炎从废柴崛起，踏上巅峰之路。" },
    { id: 2, title: "完美世界", author: "辰东", category: "玄幻", wordCount: 5580000, cover: ["#f093fb", "#f5576c"], desc: "一粒尘可填海，一根草斩尽日月星辰。石昊独断万古，荒域称尊。" },
    { id: 3, title: "遮天", author: "辰东", category: "玄幻", wordCount: 5040000, cover: ["#4facfe", "#00f2fe"], desc: "九龙拉棺，开启一段波澜壮阔的修仙之旅。叶凡逆天改命，踏破星空。" },
    { id: 4, title: "凡人修仙传", author: "忘语", category: "玄幻", wordCount: 4800000, cover: ["#43e97b", "#38f9d7"], desc: "一个普通山村少年，凭借谨慎性格和机缘，一步步修仙成道的故事。" },
    { id: 5, title: "盘龙", author: "我吃西红柿", category: "玄幻", wordCount: 3400000, cover: ["#fa709a", "#fee140"], desc: "林雷从玉佩中觉醒，修炼盘龙法则，最终成为鸿蒙掌控者的传奇。" },

    // ===== 武侠 =====
    { id: 6, title: "射雕英雄传", author: "金庸", category: "武侠", wordCount: 920000, cover: ["#a8edea", "#fed6e3"], desc: "郭靖黄蓉携手闯荡江湖，守襄阳城，侠之大者为国为民。" },
    { id: 7, title: "神雕侠侣", author: "金庸", category: "武侠", wordCount: 980000, cover: ["#ff9a9e", "#fecfef"], desc: "杨过小龙女凄美爱情，十六年之约，神雕大侠名震江湖。" },
    { id: 8, title: "天龙八部", author: "金庸", category: "武侠", wordCount: 1240000, cover: ["#ffecd2", "#fcb69f"], desc: "乔峰、段誉、虚竹三兄弟的命运交织，宋辽纷争中的恩怨情仇。" },
    { id: 9, title: "笑傲江湖", author: "金庸", category: "武侠", wordCount: 970000, cover: ["#c2e9fb", "#a1c4fd"], desc: "令狐冲洒脱不羁，独孤九剑笑傲江湖，正邪之间何为正道。" },
    { id: 10, title: "陆小凤传奇", author: "古龙", category: "武侠", wordCount: 680000, cover: ["#d4fc79", "#96e6a1"], desc: "四条眉毛的陆小凤，以机智与轻功破解一桩桩江湖奇案。" },

    // ===== 现实 =====
    { id: 11, title: "活着", author: "余华", category: "现实", wordCount: 120000, cover: ["#5ee7df", "#b490ca"], desc: "福贵历经人生苦难，亲人相继离去，依然坚韧地活着的故事。" },
    { id: 12, title: "平凡的世界", author: "路遥", category: "现实", wordCount: 1040000, cover: ["#df89b5", "#bfd9fe"], desc: "孙少安孙少平兄弟在黄土高原上奋斗拼搏的平凡而伟大的人生。" },
    { id: 13, title: "白鹿原", author: "陈忠实", category: "现实", wordCount: 500000, cover: ["#f6d365", "#fda085"], desc: "白鹿两家族半世纪的恩怨纷争，关中平原上的历史画卷。" },
    { id: 14, title: "围城", author: "钱钟书", category: "现实", wordCount: 260000, cover: ["#84fab0", "#8fd3f8"], desc: "方鸿渐留学归国后的婚姻与事业，城里的人想出去，城外的人想进来。" },
    { id: 15, title: "人世间", author: "梁晓声", category: "现实", wordCount: 1150000, cover: ["#a18cd1", "#fbc2eb"], desc: "周家三兄妹五十年的人生历程，折射中国社会的巨大变迁。" },

    // ===== 军事 =====
    { id: 16, title: "亮剑", author: "都梁", category: "军事", wordCount: 580000, cover: ["#fbc2eb", "#a6c1ee"], desc: "李云龙桀骜不驯，敢于亮剑，在抗日战争与解放战争中书写传奇。" },
    { id: 17, title: "士兵突击", author: "兰晓龙", category: "军事", wordCount: 320000, cover: ["#fdcbf1", "#e6dee9"], desc: "许三多从笨拙新兵成长为兵王，不抛弃不放弃的军旅人生。" },
    { id: 18, title: "我的团长我的团", author: "兰晓龙", category: "军事", wordCount: 450000, cover: ["#a1c4fd", "#c2e9fb"], desc: "滇西缅北战场上，一群溃兵在龙文章带领下重燃斗志，血战到底。" },
    { id: 19, title: "狼群", author: "刺血", category: "军事", wordCount: 2100000, cover: ["#fddb92", "#d1fdff"], desc: "刑天意外加入国际雇佣军狼群，在战火纷飞中淬炼成钢铁战士。" },
    { id: 20, title: "弹痕", author: "纷舞妖姬", category: "军事", wordCount: 1800000, cover: ["#ff9a44", "#fc6076"], desc: "中国陆军特种部队的铁血故事，战虎小队纵横沙场的传奇历程。" },

    // ===== 历史 =====
    { id: 21, title: "明朝那些事儿", author: "当年明月", category: "历史", wordCount: 1060000, cover: ["#ff6e7f", "#bfe9ff"], desc: "以幽默笔法讲述大明王朝276年兴衰，从朱元璋到崇祯的历史长卷。" },
    { id: 22, title: "大秦帝国", author: "孙皓晖", category: "历史", wordCount: 5040000, cover: ["#3a1c71", "#d76d77"], desc: "秦帝国从积弱到强盛再到统一六国的宏大史诗，铁血文明的精神原典。" },
    { id: 23, title: "三国演义", author: "罗贯中", category: "历史", wordCount: 600000, cover: ["#c79081", "#dfa579"], desc: "魏蜀吴三国鼎立，群雄逐鹿，诸葛亮曹操刘备等英雄辈出的乱世风云。" },
    { id: 24, title: "雍正皇帝", author: "二月河", category: "历史", wordCount: 1400000, cover: ["#ee9ca7", "#ffdde1"], desc: "雍正帝登基前后的宫廷权谋与改革之路，康雍乾盛世背后的惊心动魄。" },
    { id: 25, title: "万历十五年", author: "黄仁宇", category: "历史", wordCount: 180000, cover: ["#654ea3", "#da98b4"], desc: "以大历史观剖析万历年间看似平淡却暗藏衰亡之机的关键一年。" },

    // ===== 游戏 =====
    { id: 26, title: "全职高手", author: "蝴蝶蓝", category: "游戏", wordCount: 5300000, cover: ["#30cfd0", "#330867"], desc: "叶修被逼退役后从零开始，在荣耀网游中重返巅峰的电竞传奇。" },
    { id: 27, title: "从零开始", author: "雷云风暴", category: "游戏", wordCount: 5900000, cover: ["#a8c0ff", "#3f2b96"], desc: "紫日进入虚拟现实游戏，从新手一步步成长为传奇玩家的故事。" },
    { id: 28, title: "网游之近战法师", author: "蝴蝶蓝", category: "游戏", wordCount: 2800000, cover: ["#f7971e", "#ffd200"], desc: "武者顾飞在网游中选了法师职业，却以近战方式打出一片天地的爆笑故事。" },
    { id: 29, title: "重生之贼行天下", author: "泛舟填词", category: "游戏", wordCount: 2400000, cover: ["#ff5858", "#f09819"], desc: "重生回到游戏开服前，凭借前世记忆，盗贼苏明重走巅峰之路。" },
    { id: 30, title: "超神机械师", author: "齐佩甲", category: "游戏", wordCount: 4900000, cover: ["#0ba360", "#3cba92"], desc: "韩萧穿越成为游戏NPC，以机械师身份在星海中崛起的科幻网游巨作。" }
];

// 小说类型列表
const CATEGORIES = ["全部", "玄幻", "武侠", "现实", "军事", "历史", "游戏"];
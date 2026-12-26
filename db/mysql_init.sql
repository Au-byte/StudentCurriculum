-- StudentCurriculum · MySQL 8.0.16+ · empty database only

SET NAMES utf8mb4;

CREATE TABLE `迁移记录` (
  `版本` int NOT NULL,
  `完成时间` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`版本`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE `操作日志` (
  `流水号` bigint NOT NULL AUTO_INCREMENT,
  `时间` datetime(3) DEFAULT CURRENT_TIMESTAMP(3),
  `角色` varchar(16) NOT NULL,
  `操作人` varchar(20) NOT NULL,
  `操作` varchar(50) NOT NULL,
  `对象` varchar(100) NOT NULL,
  `说明` varchar(240) NOT NULL DEFAULT '',
  PRIMARY KEY (`流水号`),
  KEY `ix_actor` (`操作人`,`时间`),
  KEY `ix_at` (`时间`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `学期` (
  `学年` varchar(4) NOT NULL,
  `学期` bit(1) NOT NULL,
  `当前` tinyint(1) NOT NULL DEFAULT '0',
  `当前占位` tinyint GENERATED ALWAYS AS (if((`当前` = 1),1,NULL)) STORED,
  `选课开始` datetime NOT NULL,
  `选课截止` datetime NOT NULL,
  `退课截止` datetime NOT NULL,
  `录分截止` datetime NOT NULL,
  `学分上限` decimal(6,2) NOT NULL DEFAULT '30.00',
  `默认容量` int NOT NULL DEFAULT '50',
  PRIMARY KEY (`学年`,`学期`),
  UNIQUE KEY `当前占位` (`当前占位`),
  CONSTRAINT `学期_chk_1` CHECK (((`学分上限` > 0) and (`默认容量` > 0))),
  CONSTRAINT `学期_chk_2` CHECK (((`选课开始` < `选课截止`) and (`选课开始` <= `退课截止`) and (greatest(`选课截止`,`退课截止`) <= `录分截止`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `学院` (
  `学院编号` varchar(6) NOT NULL,
  `学院名称` varchar(40) NOT NULL,
  `联系电话` varchar(20) DEFAULT NULL,
  `办公地点` varchar(60) DEFAULT NULL,
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  PRIMARY KEY (`学院编号`),
  UNIQUE KEY `学院名称` (`学院名称`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `专业` (
  `专业编号` varchar(8) NOT NULL,
  `专业名称` varchar(40) NOT NULL,
  `专业方向` varchar(60) NOT NULL,
  `学院编号` varchar(6) NOT NULL,
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  PRIMARY KEY (`专业编号`),
  KEY `FK_专业_学院` (`学院编号`),
  CONSTRAINT `FK_专业_学院` FOREIGN KEY (`学院编号`) REFERENCES `学院` (`学院编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `班级` (
  `班级编号` varchar(4) NOT NULL,
  `班级名称` varchar(20) NOT NULL,
  `专业编号` varchar(8) DEFAULT NULL,
  PRIMARY KEY (`班级编号`),
  UNIQUE KEY `uq_class_major` (`班级编号`,`专业编号`),
  KEY `FK_班级_专业` (`专业编号`),
  CONSTRAINT `FK_班级_专业` FOREIGN KEY (`专业编号`) REFERENCES `专业` (`专业编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `学生` (
  `学号` varchar(12) NOT NULL,
  `姓名` varchar(20) NOT NULL,
  `性别` varchar(1) NOT NULL,
  `年龄` int NOT NULL,
  `生源所在地` varchar(20) NOT NULL,
  `已修学分总数` decimal(9,2) NOT NULL DEFAULT '0.00',
  `登录密码` varchar(255) NOT NULL,
  `班级编号` varchar(4) DEFAULT NULL,
  `单位` varchar(60) DEFAULT '计算机学院',
  `身份证号` varchar(18) DEFAULT NULL,
  `专业编号` varchar(8) DEFAULT NULL,
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  `需改密` tinyint(1) NOT NULL DEFAULT '1',
  `密码版本` int NOT NULL DEFAULT '1',
  PRIMARY KEY (`学号`),
  UNIQUE KEY `uq_card` (`身份证号`),
  KEY `FK_学生_班级` (`班级编号`),
  KEY `FK_学生_专业` (`专业编号`),
  KEY `fk_student_class_major` (`班级编号`,`专业编号`),
  CONSTRAINT `fk_student_class_major` FOREIGN KEY (`班级编号`, `专业编号`) REFERENCES `班级` (`班级编号`, `专业编号`),
  CONSTRAINT `FK_学生_专业` FOREIGN KEY (`专业编号`) REFERENCES `专业` (`专业编号`),
  CONSTRAINT `FK_学生_班级` FOREIGN KEY (`班级编号`) REFERENCES `班级` (`班级编号`),
  CONSTRAINT `chk_student_age` CHECK ((`年龄` between 1 and 120))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `教师` (
  `教师编号` varchar(5) NOT NULL,
  `姓名` varchar(20) NOT NULL,
  `性别` varchar(1) NOT NULL,
  `年龄` int NOT NULL,
  `职称` varchar(10) NOT NULL,
  `电话` varchar(20) NOT NULL,
  `登录密码` varchar(255) NOT NULL,
  `学院编号` varchar(6) NOT NULL DEFAULT 'CS',
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  `需改密` tinyint(1) NOT NULL DEFAULT '1',
  `密码版本` int NOT NULL DEFAULT '1',
  PRIMARY KEY (`教师编号`),
  KEY `fk_teacher_dept` (`学院编号`),
  CONSTRAINT `fk_teacher_dept` FOREIGN KEY (`学院编号`) REFERENCES `学院` (`学院编号`),
  CONSTRAINT `chk_teacher_age` CHECK ((`年龄` between 1 and 120))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `课程` (
  `课程编号` varchar(5) NOT NULL,
  `课程名称` varchar(20) NOT NULL,
  `学时` int NOT NULL,
  `考试或考查` bit(1) NOT NULL,
  `学分` decimal(6,2) NOT NULL,
  `开课学年` varchar(4) NOT NULL,
  `开课学期` bit(1) NOT NULL,
  `学院编号` varchar(6) NOT NULL DEFAULT 'CS',
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  PRIMARY KEY (`课程编号`),
  KEY `fk_course_dept` (`学院编号`),
  KEY `ix_course_plan` (`开课学年`,`开课学期`,`学院编号`,`在用`),
  CONSTRAINT `fk_course_dept` FOREIGN KEY (`学院编号`) REFERENCES `学院` (`学院编号`),
  CONSTRAINT `fk_plan_sem` FOREIGN KEY (`开课学年`, `开课学期`) REFERENCES `学期` (`学年`, `学期`),
  CONSTRAINT `chk_credits` CHECK (((`学分` > 0) and (`学时` > 0)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `开课情况` (
  `开课编号` varchar(15) NOT NULL,
  `课程编号` varchar(5) NOT NULL,
  `任课教师编号` varchar(5) NOT NULL,
  `开课学年` varchar(4) NOT NULL,
  `开课学期` bit(1) NOT NULL,
  `原开课编号` varchar(15) DEFAULT NULL,
  `状态` enum('正常','停开','归档') NOT NULL DEFAULT '正常',
  `认定学分` decimal(6,2) NOT NULL,
  `版本` int NOT NULL DEFAULT '0',
  `容量` int NOT NULL DEFAULT '50',
  `周几` tinyint DEFAULT NULL,
  `起始节` tinyint DEFAULT NULL,
  `结束节` tinyint DEFAULT NULL,
  PRIMARY KEY (`开课编号`),
  UNIQUE KEY `uq_offering` (`课程编号`,`任课教师编号`,`开课学年`,`开课学期`),
  UNIQUE KEY `uq_section_context` (`开课编号`,`课程编号`,`开课学年`,`开课学期`),
  KEY `FK_开课_课程` (`课程编号`),
  KEY `FK_开课_教师` (`任课教师编号`),
  KEY `ix_term_list` (`开课学年`,`开课学期`,`状态`,`课程编号`),
  KEY `ix_teach_term` (`任课教师编号`,`开课学年`,`开课学期`,`状态`),
  CONSTRAINT `fk_sem` FOREIGN KEY (`开课学年`, `开课学期`) REFERENCES `学期` (`学年`, `学期`),
  CONSTRAINT `FK_开课_教师` FOREIGN KEY (`任课教师编号`) REFERENCES `教师` (`教师编号`),
  CONSTRAINT `FK_开课_课程` FOREIGN KEY (`课程编号`) REFERENCES `课程` (`课程编号`),
  CONSTRAINT `chk_size` CHECK (((`容量` > 0) and (`认定学分` > 0))),
  CONSTRAINT `chk_slots` CHECK ((((`周几` is null) and (`起始节` is null) and (`结束节` is null)) or ((`周几` is not null) and (`起始节` is not null) and (`结束节` is not null) and (`周几` between 1 and 7) and (`起始节` between 1 and `结束节`) and (`结束节` <= 14))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `选课情况` (
  `开课编号` varchar(15) NOT NULL,
  `学号` varchar(12) NOT NULL,
  `成绩` decimal(6,3) DEFAULT NULL,
  `课程编号` varchar(5) NOT NULL,
  `开课学年` varchar(4) NOT NULL,
  `开课学期` bit(1) NOT NULL,
  `版本` int NOT NULL DEFAULT '0',
  PRIMARY KEY (`开课编号`,`学号`),
  UNIQUE KEY `uq_enroll_term` (`学号`,`开课学年`,`开课学期`,`课程编号`),
  KEY `FK_选课_学生` (`学号`),
  KEY `fk_section_context` (`开课编号`,`课程编号`,`开课学年`,`开课学期`),
  KEY `ix_stu_course` (`学号`,`课程编号`,`成绩`),
  KEY `ix_roster` (`开课编号`,`成绩`,`学号`),
  CONSTRAINT `fk_section_context` FOREIGN KEY (`开课编号`, `课程编号`, `开课学年`, `开课学期`) REFERENCES `开课情况` (`开课编号`, `课程编号`, `开课学年`, `开课学期`),
  CONSTRAINT `FK_选课_学生` FOREIGN KEY (`学号`) REFERENCES `学生` (`学号`),
  CONSTRAINT `FK_选课_开课` FOREIGN KEY (`开课编号`) REFERENCES `开课情况` (`开课编号`) ON UPDATE CASCADE,
  CONSTRAINT `chk_mark` CHECK (((`成绩` is null) or (`成绩` between 0 and 100)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `管理员` (
  `管理员编号` varchar(4) NOT NULL,
  `登录密码` varchar(255) NOT NULL,
  `需改密` tinyint(1) NOT NULL DEFAULT '1',
  `密码版本` int NOT NULL DEFAULT '1',
  `在用` tinyint(1) NOT NULL DEFAULT '1',
  PRIMARY KEY (`管理员编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `奖惩记录` (
  `记录编号` int NOT NULL AUTO_INCREMENT,
  `学号` varchar(12) NOT NULL,
  `类型` enum('奖励','处分') NOT NULL,
  `名称` varchar(80) NOT NULL,
  `级别` varchar(30) DEFAULT NULL,
  `记录日期` date NOT NULL,
  `说明` varchar(255) DEFAULT NULL,
  `登记人` varchar(20) DEFAULT NULL,
  `有效` tinyint(1) NOT NULL DEFAULT '1',
  `版本` int NOT NULL DEFAULT '0',
  `生效标识` tinyint GENERATED ALWAYS AS (if((`有效` = 1),1,NULL)) STORED,
  PRIMARY KEY (`记录编号`),
  UNIQUE KEY `UK_奖惩_业务` (`学号`,`类型`,`名称`,`记录日期`,`生效标识`),
  KEY `ix_student_rewards` (`学号`,`有效`,`记录日期`),
  CONSTRAINT `FK_奖惩_学生` FOREIGN KEY (`学号`) REFERENCES `学生` (`学号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `考试记录` (
  `考试编号` int NOT NULL AUTO_INCREMENT,
  `开课编号` varchar(15) NOT NULL,
  `考试类型` enum('正常','补考','重修') NOT NULL DEFAULT '正常',
  `考试日期` date DEFAULT NULL,
  `考试地点` varchar(60) DEFAULT NULL,
  `说明` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`考试编号`),
  UNIQUE KEY `UK_考试_业务` (`开课编号`,`考试类型`,`考试日期`),
  CONSTRAINT `FK_考试_开课` FOREIGN KEY (`开课编号`) REFERENCES `开课情况` (`开课编号`) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `补考重修记录` (
  `记录编号` int NOT NULL AUTO_INCREMENT,
  `学号` varchar(12) NOT NULL,
  `开课编号` varchar(15) NOT NULL,
  `类型` enum('补考','重修') NOT NULL,
  `原成绩` decimal(6,3) DEFAULT NULL,
  `登记成绩` decimal(6,3) DEFAULT NULL,
  `状态` enum('待安排','已通过','未通过') NOT NULL DEFAULT '待安排',
  `登记日期` date NOT NULL,
  `备注` varchar(255) DEFAULT NULL,
  `版本` int NOT NULL DEFAULT '0',
  `有效` tinyint(1) NOT NULL DEFAULT '1',
  `待办` tinyint GENERATED ALWAYS AS (if(((`登记成绩` is null) and (`有效` = 1)),1,NULL)) STORED,
  `生效标识` tinyint GENERATED ALWAYS AS (if((`有效` = 1),1,NULL)) STORED,
  PRIMARY KEY (`记录编号`),
  UNIQUE KEY `uq_pending` (`学号`,`开课编号`,`待办`),
  UNIQUE KEY `UK_补考重修_业务` (`学号`,`开课编号`,`类型`,`登记日期`,`生效标识`),
  KEY `FK_补考重修_开课` (`开课编号`),
  KEY `ix_resit_marks` (`开课编号`,`学号`,`有效`,`登记成绩`),
  CONSTRAINT `fk_makeup_enrollment` FOREIGN KEY (`开课编号`, `学号`) REFERENCES `选课情况` (`开课编号`, `学号`),
  CONSTRAINT `FK_补考重修_学生` FOREIGN KEY (`学号`) REFERENCES `学生` (`学号`),
  CONSTRAINT `FK_补考重修_开课` FOREIGN KEY (`开课编号`) REFERENCES `开课情况` (`开课编号`) ON UPDATE CASCADE,
  CONSTRAINT `chk_makeup` CHECK (((`原成绩` is not null) and (`原成绩` >= 0) and (`原成绩` < 60) and (((`登记成绩` is null) and (`状态` = _utf8mb4'待安排')) or ((`登记成绩` is not null) and (((`登记成绩` >= 60) and (`登记成绩` <= 100) and (`状态` = _utf8mb4'已通过')) or ((`登记成绩` >= 0) and (`登记成绩` < 60) and (`状态` = _utf8mb4'未通过')))))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `角色` (
  `角色编号` varchar(20) NOT NULL,
  `角色名称` varchar(30) NOT NULL,
  `说明` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`角色编号`),
  UNIQUE KEY `角色名称` (`角色名称`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `权限` (
  `权限编号` varchar(30) NOT NULL,
  `权限名称` varchar(50) NOT NULL,
  `模块名称` varchar(50) NOT NULL,
  `说明` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`权限编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `角色权限` (
  `角色编号` varchar(20) NOT NULL,
  `权限编号` varchar(30) NOT NULL,
  PRIMARY KEY (`角色编号`,`权限编号`),
  KEY `FK_角色权限_权限` (`权限编号`),
  CONSTRAINT `FK_角色权限_权限` FOREIGN KEY (`权限编号`) REFERENCES `权限` (`权限编号`),
  CONSTRAINT `FK_角色权限_角色` FOREIGN KEY (`角色编号`) REFERENCES `角色` (`角色编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `未开课` (
  `课程编号` varchar(5) NOT NULL,
  `课程名称` varchar(20) NOT NULL,
  `学时` int NOT NULL,
  `考试或考查` bit(1) NOT NULL,
  `学分` float NOT NULL,
  PRIMARY KEY (`课程编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE `未选课` (
  `开课编号` varchar(15) NOT NULL,
  `课程编号` varchar(5) NOT NULL,
  `任课教师编号` varchar(5) NOT NULL,
  `开课学年` varchar(4) NOT NULL,
  `开课学期` bit(1) NOT NULL,
  PRIMARY KEY (`开课编号`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE VIEW `学生扩展信息查询` AS
SELECT s.`学号`, s.`姓名`, s.`单位`, s.`年龄`, s.`性别`, s.`身份证号`,
       s.`生源所在地`, s.`已修学分总数`, b.`班级编号`, b.`班级名称`,
       p.`专业编号`, p.`专业名称`, p.`专业方向`, x.`学院编号`, x.`学院名称`
FROM `学生` s
LEFT JOIN `班级` b ON s.`班级编号` = b.`班级编号`
LEFT JOIN `专业` p ON s.`专业编号` = p.`专业编号`
LEFT JOIN `学院` x ON p.`学院编号` = x.`学院编号`;

CREATE VIEW 有效成绩 AS
SELECT sc.学号,sc.开课编号,sc.课程编号,sc.开课学年,sc.开课学期,sc.成绩 AS 原成绩,sc.版本,
 CASE WHEN m.最高 IS NULL THEN sc.成绩 ELSE GREATEST(sc.成绩,m.最高) END AS 成绩,
 k.认定学分 AS 学分,k.任课教师编号 AS 教师编号
FROM 选课情况 sc JOIN 开课情况 k ON k.开课编号=sc.开课编号
LEFT JOIN (SELECT 学号,开课编号,MAX(登记成绩) 最高 FROM 补考重修记录 WHERE 有效=1 GROUP BY 学号,开课编号) m
 ON sc.学号=m.学号 AND sc.开课编号=m.开课编号;

CREATE VIEW 计分课程 AS
SELECT v.*,ROW_NUMBER() OVER(PARTITION BY 学号,课程编号 ORDER BY 成绩 DESC,开课学年 DESC,开课学期 DESC,开课编号) AS 顺序
 FROM 有效成绩 v WHERE 成绩 IS NOT NULL;

CREATE VIEW 学分汇总 AS
SELECT s.学号,COALESCE(SUM(IF(v.成绩>=60,v.学分,0)),0) AS 学分
FROM 学生 s LEFT JOIN 计分课程 v ON s.学号=v.学号 AND v.顺序=1 GROUP BY s.学号;

CREATE VIEW 学生成绩统计 AS
SELECT v.学号,s.姓名,v.开课学年 学年,v.开课学期 学期,c.课程名称,v.成绩,v.开课编号,v.教师编号,v.课程编号,s.已修学分总数
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON v.课程编号=c.课程编号;

CREATE VIEW 每门课平均成绩 AS
 SELECT 开课编号 课程号,AVG(成绩) 平均成绩 FROM 有效成绩 GROUP BY 开课编号;

CREATE VIEW 单门课学分绩点统计 AS
 SELECT v.学号,s.姓名,v.开课编号,c.课程名称,
 CASE WHEN v.成绩 IS NULL THEN NULL WHEN v.成绩>=60 THEN (1+(v.成绩-60)*0.1)*v.学分 ELSE 0 END 课程学分绩点
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON c.课程编号=v.课程编号;

CREATE VIEW 均绩 AS
 SELECT 学号,ROUND(SUM(IF(成绩>=60,(1+(成绩-60)*0.1)*学分,0))/NULLIF(SUM(学分),0),3) 均绩
 FROM 计分课程 WHERE 顺序=1 GROUP BY 学号;

CREATE VIEW 班级成绩统计 AS
 SELECT b.班级编号,b.班级名称,v.开课学年,v.开课学期,c.课程编号,c.课程名称,COUNT(*) 选课人数,
 ROUND(AVG(v.成绩),2) 平均成绩,COUNT(IF(v.成绩>=60,1,NULL)) 及格人数,
 COUNT(IF(v.成绩<60,1,NULL)) 不及格人数,COUNT(*)-COUNT(v.成绩) 待录入
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 班级 b ON b.班级编号=s.班级编号
 JOIN 课程 c ON c.课程编号=v.课程编号 GROUP BY b.班级编号,b.班级名称,v.开课学年,v.开课学期,c.课程编号,c.课程名称;

CREATE VIEW 学生奖惩统计 AS
 SELECT s.学号,s.姓名,COUNT(IF(r.类型='奖励',1,NULL)) 奖励次数,COUNT(IF(r.类型='处分',1,NULL)) 处分次数
 FROM 学生 s LEFT JOIN 奖惩记录 r ON s.学号=r.学号 AND r.有效=1 GROUP BY s.学号,s.姓名;

CREATE PROCEDURE 更新已修学分(IN p_学号 VARCHAR(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)
 UPDATE 学生 s SET 已修学分总数=(SELECT COALESCE(SUM(IF(成绩>=60,学分,0)),0) FROM 计分课程 WHERE 学号=p_学号 AND 顺序=1) WHERE s.学号=p_学号;

CREATE VIEW 学生所学课程及学分统计 AS
 SELECT v.学号,s.姓名,c.课程名称,v.学分,v.课程编号,v.开课学年,v.开课学期,c.学时,c.考试或考查,v.开课编号
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON v.课程编号=c.课程编号;

CREATE VIEW 教师任课查询 AS
 SELECT t.教师编号,t.姓名,c.课程编号,c.课程名称,k.开课编号,k.开课学年,k.开课学期,c.学时,k.认定学分 学分,c.考试或考查
 FROM 开课情况 k JOIN 教师 t ON k.任课教师编号=t.教师编号 JOIN 课程 c ON k.课程编号=c.课程编号 WHERE k.状态<>'停开';

CREATE VIEW 教学班信息 AS
 SELECT k.*,c.课程名称,c.学院编号,c.学时,IF(c.考试或考查=1,'考查','考试') 考核方式,t.姓名 任课教师,x.学院名称,
 IF(k.开课学期=1,'上学期','下学期') 学期名,
 IF(k.周几 IS NULL,'未排课',CONCAT('周',SUBSTRING('一二三四五六日',k.周几,1),' 第',k.起始节,'–',k.结束节,'节')) 上课时间,
 COALESCE(n.人数,0) 人数, k.容量-COALESCE(n.人数,0) 余量,
 (c.在用 AND t.在用 AND x.在用 AND k.状态='正常') 可用
 FROM 开课情况 k JOIN 课程 c ON c.课程编号=k.课程编号 JOIN 学院 x ON x.学院编号=c.学院编号
 JOIN 教师 t ON t.教师编号=k.任课教师编号 LEFT JOIN (SELECT 开课编号,COUNT(*) 人数 FROM 选课情况 GROUP BY 开课编号) n ON n.开课编号=k.开课编号;

CREATE PROCEDURE 查找未选课程(IN sno VARCHAR(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN sem BIT)
 SELECT k.* FROM 教学班信息 k JOIN 学期 q ON q.学年=k.开课学年 AND q.学期=k.开课学期
 WHERE k.开课学年=yr AND k.开课学期=sem AND k.可用 AND q.当前 AND NOW() BETWEEN q.选课开始 AND q.选课截止
 AND NOT EXISTS(SELECT 1 FROM 选课情况 s WHERE s.学号=sno AND s.课程编号=k.课程编号 AND s.开课学年=yr AND s.开课学期=sem)
 AND NOT EXISTS(SELECT 1 FROM 有效成绩 v WHERE v.学号=sno AND v.课程编号=k.课程编号 AND v.成绩>=60);

CREATE PROCEDURE 查找未开课程(IN tid VARCHAR(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN sem BIT)
 SELECT c.* FROM 课程 c JOIN 教师 t ON t.学院编号=c.学院编号 WHERE t.教师编号=tid AND c.在用 AND c.开课学年=yr AND c.开课学期=sem
 AND NOT EXISTS(SELECT 1 FROM 开课情况 k WHERE k.任课教师编号=tid AND k.课程编号=c.课程编号 AND k.开课学年=yr AND k.开课学期=sem AND k.状态<>'停开');

CREATE PROCEDURE 生成学生成绩报表(IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)
 SELECT 学号,姓名,学年,学期,课程名称,成绩,已修学分总数 FROM 学生成绩统计 WHERE yr IS NULL OR yr='' OR 学年=yr ORDER BY 学号,学年,学期,课程名称;

INSERT INTO `角色` (`角色编号`, `角色名称`, `说明`) VALUES ('ADMIN','管理员','维护基础数据和系统配置'),('STUDENT','学生','选课和查询个人信息'),('TEACHER','教师','开课、查询和录入成绩');

INSERT INTO `权限` (`权限编号`, `权限名称`, `模块名称`, `说明`) VALUES ('ACCOUNT_MANAGE','管理员维护','系统','管理员账号维护'),('AUDIT_VIEW','操作记录','系统','只读查询'),('COURSE_MANAGE','课程管理','基础数据','维护课程信息'),('COURSE_SELECT','学生选课','选课管理','学生选课和退选'),('GRADE_INPUT','成绩录入','成绩管理','教师登记成绩'),('MAKEUP_RETAKE','补考重修管理','成绩管理','维护补考和重修记录'),('ORG_MANAGE','院系专业管理','基础数据','维护学院和专业信息'),('REPORT_VIEW','统计报表','报表统计','查看统计查询和报表'),('REWARD_MANAGE','奖惩管理','学生管理','维护学生奖惩记录'),('SELF','个人资料','账号','查看本人资料和修改密码'),('STUDENT_MANAGE','学生管理','基础数据','维护学生基础信息'),('TEACH','教学管理','开课','查看任教课程和排名'),('TEACHER_MANAGE','教师管理','基础数据','维护教师基础信息'),('TERM_MANAGE','学期维护','系统','学期及教学班设置');

INSERT INTO `角色权限` (`角色编号`, `权限编号`) VALUES ('ADMIN','ACCOUNT_MANAGE'),('ADMIN','AUDIT_VIEW'),('ADMIN','COURSE_MANAGE'),('STUDENT','COURSE_SELECT'),('TEACHER','GRADE_INPUT'),('ADMIN','MAKEUP_RETAKE'),('ADMIN','ORG_MANAGE'),('ADMIN','REPORT_VIEW'),('STUDENT','REPORT_VIEW'),('TEACHER','REPORT_VIEW'),('ADMIN','REWARD_MANAGE'),('ADMIN','SELF'),('STUDENT','SELF'),('TEACHER','SELF'),('ADMIN','STUDENT_MANAGE'),('TEACHER','TEACH'),('ADMIN','TEACHER_MANAGE'),('ADMIN','TERM_MANAGE');

INSERT INTO 迁移记录 (版本) VALUES (1),(2),(3),(4);

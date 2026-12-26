SET NAMES utf8mb4;
CREATE TABLE 学期 (
 学年 VARCHAR(4) NOT NULL, 学期 BIT NOT NULL, 当前 BOOLEAN NOT NULL DEFAULT 0,
 当前占位 TINYINT GENERATED ALWAYS AS (IF(当前=1,1,NULL)) STORED UNIQUE,
 选课开始 DATETIME NOT NULL,选课截止 DATETIME NOT NULL,退课截止 DATETIME NOT NULL,录分截止 DATETIME NOT NULL,
 学分上限 DECIMAL(6,2) NOT NULL DEFAULT 30,默认容量 INT NOT NULL DEFAULT 50,
 PRIMARY KEY(学年,学期), CHECK(学分上限>0 AND 默认容量>0),
 CHECK(选课开始<选课截止 AND 选课开始<=退课截止 AND GREATEST(选课截止,退课截止)<=录分截止)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
-- Existing demo labels are preserved. All windows are editable after the migration.
INSERT INTO 学期(学年,学期,选课开始,选课截止,退课截止,录分截止)
 SELECT y,t,CURDATE()-INTERVAL 180 DAY,CURDATE()-INTERVAL 130 DAY,CURDATE()-INTERVAL 120 DAY,CURDATE()-INTERVAL 1 DAY
 FROM (SELECT 开课学年 y,开课学期 t FROM 开课情况 UNION SELECT 开课学年,开课学期 FROM 课程) terms_found;
UPDATE 学期 SET 当前=1,选课开始=CURDATE()-INTERVAL 1 DAY,选课截止=CURDATE()+INTERVAL 30 DAY,
 退课截止=CURDATE()+INTERVAL 45 DAY,录分截止=CURDATE()+INTERVAL 165 DAY ORDER BY 学年 DESC,学期 ASC LIMIT 1;
ALTER TABLE 教师 ADD CONSTRAINT fk_teacher_dept FOREIGN KEY(学院编号) REFERENCES 学院(学院编号), ADD CONSTRAINT chk_teacher_age CHECK(年龄 BETWEEN 1 AND 120);
ALTER TABLE 学生 ADD UNIQUE KEY uq_card(身份证号), ADD CONSTRAINT chk_student_age CHECK(年龄 BETWEEN 1 AND 120);
ALTER TABLE 课程 ADD CONSTRAINT fk_course_dept FOREIGN KEY(学院编号) REFERENCES 学院(学院编号),
 ADD CONSTRAINT chk_credits CHECK(学分>0 AND 学时>0),
 ADD CONSTRAINT fk_plan_sem FOREIGN KEY(开课学年,开课学期) REFERENCES 学期(学年,学期);
ALTER TABLE 开课情况 ADD COLUMN 容量 INT NOT NULL DEFAULT 50,
 ADD COLUMN 周几 TINYINT,ADD COLUMN 起始节 TINYINT,ADD COLUMN 结束节 TINYINT,
 ADD CONSTRAINT chk_slots CHECK((周几 IS NULL AND 起始节 IS NULL AND 结束节 IS NULL)
 OR (周几 IS NOT NULL AND 起始节 IS NOT NULL AND 结束节 IS NOT NULL AND 周几 BETWEEN 1 AND 7 AND 起始节 BETWEEN 1 AND 结束节 AND 结束节<=14)),
 ADD CONSTRAINT chk_size CHECK(容量>0 AND 认定学分>0),
 ADD CONSTRAINT fk_sem FOREIGN KEY(开课学年,开课学期) REFERENCES 学期(学年,学期);
UPDATE 开课情况 k SET 容量=GREATEST(容量,(SELECT COUNT(*) FROM 选课情况 s WHERE s.开课编号=k.开课编号));
ALTER TABLE 选课情况 ADD CONSTRAINT chk_mark CHECK(成绩 IS NULL OR 成绩 BETWEEN 0 AND 100);
ALTER TABLE 补考重修记录 ADD CONSTRAINT fk_makeup_enrollment FOREIGN KEY(开课编号,学号) REFERENCES 选课情况(开课编号,学号),
 ADD CONSTRAINT chk_makeup CHECK(原成绩 IS NOT NULL AND 原成绩>=0 AND 原成绩<60 AND
 ((登记成绩 IS NULL AND 状态='待安排') OR
 (登记成绩 IS NOT NULL AND ((登记成绩>=60 AND 登记成绩<=100 AND 状态='已通过') OR (登记成绩>=0 AND 登记成绩<60 AND 状态='未通过')))));
ALTER TABLE 补考重修记录 ADD COLUMN 待办 TINYINT GENERATED ALWAYS AS (IF(登记成绩 IS NULL AND 有效=1,1,NULL)) STORED,
 ADD UNIQUE KEY uq_pending(学号,开课编号,待办);
-- A student's major must match their class. Keep voided records without blocking a corrected re-entry.
ALTER TABLE 班级 ADD UNIQUE KEY uq_class_major (班级编号,专业编号);
ALTER TABLE 学生 ADD CONSTRAINT fk_student_class_major FOREIGN KEY (班级编号,专业编号) REFERENCES 班级(班级编号,专业编号);
ALTER TABLE 奖惩记录 ADD COLUMN 生效标识 TINYINT GENERATED ALWAYS AS (IF(有效=1,1,NULL)) STORED,
 DROP INDEX UK_奖惩_业务, ADD UNIQUE KEY UK_奖惩_业务 (学号,类型,名称,记录日期,生效标识);
ALTER TABLE 补考重修记录 ADD COLUMN 生效标识 TINYINT GENERATED ALWAYS AS (IF(有效=1,1,NULL)) STORED,
 DROP INDEX UK_补考重修_业务, ADD UNIQUE KEY UK_补考重修_业务 (学号,开课编号,类型,登记日期,生效标识);
CREATE OR REPLACE VIEW 学生所学课程及学分统计 AS
 SELECT v.学号,s.姓名,c.课程名称,v.学分,v.课程编号,v.开课学年,v.开课学期,c.学时,c.考试或考查,v.开课编号
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON v.课程编号=c.课程编号;
CREATE OR REPLACE VIEW 教师任课查询 AS
 SELECT t.教师编号,t.姓名,c.课程编号,c.课程名称,k.开课编号,k.开课学年,k.开课学期,c.学时,k.认定学分 学分,c.考试或考查
 FROM 开课情况 k JOIN 教师 t ON k.任课教师编号=t.教师编号 JOIN 课程 c ON k.课程编号=c.课程编号 WHERE k.状态<>'停开';
CREATE OR REPLACE VIEW 教学班信息 AS
 SELECT k.*,c.课程名称,c.学院编号,c.学时,IF(c.考试或考查=1,'考查','考试') 考核方式,t.姓名 任课教师,x.学院名称,
 IF(k.开课学期=1,'上学期','下学期') 学期名,
 IF(k.周几 IS NULL,'未排课',CONCAT('周',SUBSTRING('一二三四五六日',k.周几,1),' 第',k.起始节,'–',k.结束节,'节')) 上课时间,
 COALESCE(n.人数,0) 人数, k.容量-COALESCE(n.人数,0) 余量,
 (c.在用 AND t.在用 AND x.在用 AND k.状态='正常') 可用
 FROM 开课情况 k JOIN 课程 c ON c.课程编号=k.课程编号 JOIN 学院 x ON x.学院编号=c.学院编号
 JOIN 教师 t ON t.教师编号=k.任课教师编号 LEFT JOIN (SELECT 开课编号,COUNT(*) 人数 FROM 选课情况 GROUP BY 开课编号) n ON n.开课编号=k.开课编号;
-- Return rows directly. No persistent, shared scratch tables.
DROP PROCEDURE IF EXISTS 查找未选课程;
CREATE PROCEDURE 查找未选课程(IN sno VARCHAR(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN sem BIT)
 SELECT k.* FROM 教学班信息 k JOIN 学期 q ON q.学年=k.开课学年 AND q.学期=k.开课学期
 WHERE k.开课学年=yr AND k.开课学期=sem AND k.可用 AND q.当前 AND NOW() BETWEEN q.选课开始 AND q.选课截止
 AND NOT EXISTS(SELECT 1 FROM 选课情况 s WHERE s.学号=sno AND s.课程编号=k.课程编号 AND s.开课学年=yr AND s.开课学期=sem)
 AND NOT EXISTS(SELECT 1 FROM 有效成绩 v WHERE v.学号=sno AND v.课程编号=k.课程编号 AND v.成绩>=60);
DROP PROCEDURE IF EXISTS 查找未开课程;
CREATE PROCEDURE 查找未开课程(IN tid VARCHAR(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci,IN sem BIT)
 SELECT c.* FROM 课程 c JOIN 教师 t ON t.学院编号=c.学院编号 WHERE t.教师编号=tid AND c.在用 AND c.开课学年=yr AND c.开课学期=sem
 AND NOT EXISTS(SELECT 1 FROM 开课情况 k WHERE k.任课教师编号=tid AND k.课程编号=c.课程编号 AND k.开课学年=yr AND k.开课学期=sem AND k.状态<>'停开');
DROP PROCEDURE IF EXISTS 生成学生成绩报表;
CREATE PROCEDURE 生成学生成绩报表(IN yr VARCHAR(4) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)
 SELECT 学号,姓名,学年,学期,课程名称,成绩,已修学分总数 FROM 学生成绩统计 WHERE yr IS NULL OR yr='' OR 学年=yr ORDER BY 学号,学年,学期,课程名称;
INSERT INTO 迁移记录(版本) VALUES(3);

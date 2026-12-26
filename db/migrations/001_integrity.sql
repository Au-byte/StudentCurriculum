-- For the supplied legacy schema. Run on a verified copy before cutover.
SET NAMES utf8mb4;
CREATE TABLE 迁移记录 (版本 INT PRIMARY KEY,完成时间 DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE 操作日志 (
  流水号 BIGINT PRIMARY KEY AUTO_INCREMENT, 时间 DATETIME(3) DEFAULT CURRENT_TIMESTAMP(3),
  角色 VARCHAR(16) NOT NULL, 操作人 VARCHAR(20) NOT NULL, 操作 VARCHAR(50) NOT NULL,
  对象 VARCHAR(100) NOT NULL, 说明 VARCHAR(240) NOT NULL DEFAULT '',
  INDEX ix_actor (操作人,时间), INDEX ix_at (时间)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
ALTER TABLE 学生 ADD COLUMN 在用 BOOLEAN NOT NULL DEFAULT TRUE, MODIFY 已修学分总数 DECIMAL(9,2) NOT NULL DEFAULT 0;
ALTER TABLE 教师 ADD COLUMN 在用 BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE 学院 ADD COLUMN 在用 BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE 专业 ADD COLUMN 在用 BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE 课程 ADD COLUMN 在用 BOOLEAN NOT NULL DEFAULT TRUE, MODIFY 学分 DECIMAL(6,2) NOT NULL;
ALTER TABLE 开课情况 ADD COLUMN 原开课编号 VARCHAR(15) NULL,
 ADD COLUMN 状态 ENUM('正常','停开','归档') NOT NULL DEFAULT '正常',
 ADD COLUMN 认定学分 DECIMAL(6,2), ADD COLUMN 版本 INT NOT NULL DEFAULT 0,
 ADD UNIQUE KEY uq_offering (课程编号,任课教师编号,开课学年,开课学期),
 ADD UNIQUE KEY uq_section_context (开课编号,课程编号,开课学年,开课学期);
ALTER TABLE 选课情况 DROP FOREIGN KEY FK_选课_开课;
ALTER TABLE 考试记录 DROP FOREIGN KEY FK_考试_开课;
ALTER TABLE 补考重修记录 DROP FOREIGN KEY FK_补考重修_开课;
ALTER TABLE 选课情况 ADD CONSTRAINT FK_选课_开课 FOREIGN KEY(开课编号) REFERENCES 开课情况(开课编号) ON UPDATE CASCADE;
ALTER TABLE 考试记录 ADD CONSTRAINT FK_考试_开课 FOREIGN KEY(开课编号) REFERENCES 开课情况(开课编号) ON UPDATE CASCADE;
ALTER TABLE 补考重修记录 ADD CONSTRAINT FK_补考重修_开课 FOREIGN KEY(开课编号) REFERENCES 开课情况(开课编号) ON UPDATE CASCADE;
UPDATE 开课情况 k JOIN 课程 c ON c.课程编号=k.课程编号 SET k.认定学分=c.学分,k.原开课编号=k.开课编号;
-- Only repair legacy embedded years. Application treats every section key as opaque.
UPDATE 开课情况 SET 开课编号=CONCAT(课程编号,任课教师编号,开课学年,开课学期+0)
WHERE CHAR_LENGTH(开课编号)=15 AND LEFT(开课编号,10)=CONCAT(课程编号,任课教师编号)
 AND SUBSTRING(开课编号,11,4)<>开课学年;
ALTER TABLE 开课情况 MODIFY 认定学分 DECIMAL(6,2) NOT NULL;
ALTER TABLE 选课情况 ADD COLUMN 课程编号 VARCHAR(5), ADD COLUMN 开课学年 VARCHAR(4), ADD COLUMN 开课学期 BIT,
 MODIFY 成绩 DECIMAL(6,3) NULL, ADD COLUMN 版本 INT NOT NULL DEFAULT 0;
UPDATE 选课情况 s JOIN 开课情况 k ON k.开课编号=s.开课编号
SET s.课程编号=k.课程编号,s.开课学年=k.开课学年,s.开课学期=k.开课学期;
ALTER TABLE 选课情况 MODIFY 课程编号 VARCHAR(5) NOT NULL, MODIFY 开课学年 VARCHAR(4) NOT NULL, MODIFY 开课学期 BIT NOT NULL,
 ADD UNIQUE KEY uq_enroll_term (学号,开课学年,开课学期,课程编号),
 ADD CONSTRAINT fk_section_context FOREIGN KEY(开课编号,课程编号,开课学年,开课学期)
 REFERENCES 开课情况(开课编号,课程编号,开课学年,开课学期);
ALTER TABLE 补考重修记录 MODIFY 原成绩 DECIMAL(6,3), MODIFY 登记成绩 DECIMAL(6,3), ADD COLUMN 版本 INT NOT NULL DEFAULT 0,
 ADD COLUMN 有效 BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE 奖惩记录 ADD COLUMN 有效 BOOLEAN NOT NULL DEFAULT TRUE, ADD COLUMN 版本 INT NOT NULL DEFAULT 0;

CREATE OR REPLACE VIEW 有效成绩 AS
SELECT sc.学号,sc.开课编号,sc.课程编号,sc.开课学年,sc.开课学期,sc.成绩 AS 原成绩,sc.版本,
 CASE WHEN m.最高 IS NULL THEN sc.成绩 ELSE GREATEST(sc.成绩,m.最高) END AS 成绩,
 k.认定学分 AS 学分,k.任课教师编号 AS 教师编号
FROM 选课情况 sc JOIN 开课情况 k ON k.开课编号=sc.开课编号
LEFT JOIN (SELECT 学号,开课编号,MAX(登记成绩) 最高 FROM 补考重修记录 WHERE 有效=1 GROUP BY 学号,开课编号) m
 ON sc.学号=m.学号 AND sc.开课编号=m.开课编号;

CREATE OR REPLACE VIEW 计分课程 AS
SELECT v.*,ROW_NUMBER() OVER(PARTITION BY 学号,课程编号 ORDER BY 成绩 DESC,开课学年 DESC,开课学期 DESC,开课编号) AS 顺序
 FROM 有效成绩 v WHERE 成绩 IS NOT NULL;
CREATE OR REPLACE VIEW 学分汇总 AS
SELECT s.学号,COALESCE(SUM(IF(v.成绩>=60,v.学分,0)),0) AS 学分
FROM 学生 s LEFT JOIN 计分课程 v ON s.学号=v.学号 AND v.顺序=1 GROUP BY s.学号;
CREATE OR REPLACE VIEW 学生成绩统计 AS
SELECT v.学号,s.姓名,v.开课学年 学年,v.开课学期 学期,c.课程名称,v.成绩,v.开课编号,v.教师编号,v.课程编号,s.已修学分总数
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON v.课程编号=c.课程编号;
CREATE OR REPLACE VIEW 每门课平均成绩 AS
 SELECT 开课编号 课程号,AVG(成绩) 平均成绩 FROM 有效成绩 GROUP BY 开课编号;
CREATE OR REPLACE VIEW 单门课学分绩点统计 AS
 SELECT v.学号,s.姓名,v.开课编号,c.课程名称,
 CASE WHEN v.成绩 IS NULL THEN NULL WHEN v.成绩>=60 THEN (1+(v.成绩-60)*0.1)*v.学分 ELSE 0 END 课程学分绩点
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 课程 c ON c.课程编号=v.课程编号;
CREATE OR REPLACE VIEW 均绩 AS
 SELECT 学号,ROUND(SUM(IF(成绩>=60,(1+(成绩-60)*0.1)*学分,0))/NULLIF(SUM(学分),0),3) 均绩
 FROM 计分课程 WHERE 顺序=1 GROUP BY 学号;
CREATE OR REPLACE VIEW 班级成绩统计 AS
 SELECT b.班级编号,b.班级名称,v.开课学年,v.开课学期,c.课程编号,c.课程名称,COUNT(*) 选课人数,
 ROUND(AVG(v.成绩),2) 平均成绩,COUNT(IF(v.成绩>=60,1,NULL)) 及格人数,
 COUNT(IF(v.成绩<60,1,NULL)) 不及格人数,COUNT(*)-COUNT(v.成绩) 待录入
 FROM 有效成绩 v JOIN 学生 s ON s.学号=v.学号 JOIN 班级 b ON b.班级编号=s.班级编号
 JOIN 课程 c ON c.课程编号=v.课程编号 GROUP BY b.班级编号,b.班级名称,v.开课学年,v.开课学期,c.课程编号,c.课程名称;
CREATE OR REPLACE VIEW 学生奖惩统计 AS
 SELECT s.学号,s.姓名,COUNT(IF(r.类型='奖励',1,NULL)) 奖励次数,COUNT(IF(r.类型='处分',1,NULL)) 处分次数
 FROM 学生 s LEFT JOIN 奖惩记录 r ON s.学号=r.学号 AND r.有效=1 GROUP BY s.学号,s.姓名;
DROP PROCEDURE IF EXISTS 更新已修学分;
CREATE PROCEDURE 更新已修学分(IN p_学号 VARCHAR(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)
 UPDATE 学生 s SET 已修学分总数=(SELECT COALESCE(SUM(IF(成绩>=60,学分,0)),0) FROM 计分课程 WHERE 学号=p_学号 AND 顺序=1) WHERE s.学号=p_学号;
UPDATE 学生 s JOIN 学分汇总 v ON v.学号=s.学号 SET s.已修学分总数=v.学分;
INSERT INTO 迁移记录(版本) VALUES(1);

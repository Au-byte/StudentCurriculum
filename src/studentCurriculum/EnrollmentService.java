package studentCurriculum;

import java.math.BigDecimal;
import java.sql.SQLException;
import java.util.UUID;
import static studentCurriculum.Problem.*;
import studentCurriculum.Db.Row;

/** Lock order for enrollment is actor, term, then offering. Term edits use an exclusive lock. */
final class EnrollmentService {
    private final Db db;
    private final Account user;
    EnrollmentService(Db db, Account user){this.db=db;this.user=user;}

    static Row term(Db db, String year,int term, boolean exclusive) throws SQLException {
        return db.need("SELECT *, (当前=1 AND NOW() BETWEEN 选课开始 AND 选课截止) 可选,"
            +"(当前=1 AND NOW() BETWEEN 选课开始 AND 退课截止) 可退,"
            +"(NOW() BETWEEN 选课开始 AND 录分截止) 可录 FROM 学期 WHERE 学年=? AND 学期=?"
            +(exclusive?" FOR UPDATE":" FOR SHARE"), year,term);
    }
    static Row sectionTerm(Db db,String key,boolean exclusive) throws SQLException {
        Row section=db.need("SELECT 开课学年,开课学期+0 期 FROM 开课情况 WHERE 开课编号=?",key);
        return term(db,section.s("开课学年"),section.n("期"),exclusive);
    }
    private Row lockSection(String key) throws SQLException {
        return db.need("SELECT *,开课学期+0 期 FROM 开课情况 WHERE 开课编号=? FOR UPDATE",key);
    }
    String choose(String key) throws SQLException {
        Row sem=sectionTerm(db,key,false);
        require(sem.yes("可选"),"当前不在本学期选课时段内。");
        Row k=lockSection(key);
        require(db.need("SELECT 可用 FROM 教学班信息 WHERE 开课编号=?",key).yes("可用"),"该教学班已停开或停用。");
        String course=k.s("课程编号"),year=k.s("开课学年");
        int term=k.n("期");
        require(!db.exists("SELECT 1 FROM 选课情况 WHERE 学号=? AND 开课学年=? AND 开课学期=? AND 课程编号=?",user.id,year,term,course),
            "本学期已选该课程，不能重复选择其他教学班。");
        require(!db.exists("SELECT 1 FROM 有效成绩 WHERE 学号=? AND 课程编号=? AND 成绩>=60",user.id,course),"已通过该课程。");
        require(db.count("SELECT COUNT(*) FROM 选课情况 WHERE 开课编号=?",key)<k.n("容量"),"名额已满，请选择其他教学班。");
        BigDecimal total=db.need("SELECT COALESCE(SUM(k.认定学分),0) 学分 FROM 选课情况 s JOIN 开课情况 k USING(开课编号) "
            +"WHERE s.学号=? AND s.开课学年=? AND s.开课学期=?",user.id,year,term).number("学分");
        require(total.add(k.number("认定学分")).compareTo(sem.number("学分上限"))<=0,"超过本学期学分上限。");
        if(k.n("周几")>0){
            require(!db.exists("SELECT 1 FROM 选课情况 s JOIN 开课情况 x USING(开课编号) WHERE s.学号=? AND s.开课学年=? AND s.开课学期=?"
                +" AND x.周几=? AND x.起始节<=? AND x.结束节>=?",user.id,year,term,k.n("周几"),k.n("结束节"),k.n("起始节")),
                "与已选课程上课时间冲突。");
        }
        changed(db.update("INSERT INTO 选课情况(开课编号,学号,课程编号,开课学年,开课学期) VALUES(?,?,?,?,?)",key,user.id,course,year,term));
        db.audit(user,"选课",key,course);
        return "选课成功，可在“我的课程”查看。";
    }
    String drop(String key) throws SQLException {
        Row sem=sectionTerm(db,key,false);
        require(sem.yes("可退"),"已超过退课截止时间，或该课程不属于当前学期。");
        Row k=lockSection(key);
        require("正常".equals(k.s("状态")),"教学班已停开或归档。");
        Row sc=db.need("SELECT 成绩 FROM 选课情况 WHERE 开课编号=? AND 学号=? FOR UPDATE",key,user.id);
        require(sc.s("成绩").isEmpty() && !db.exists("SELECT 1 FROM 补考重修记录 WHERE 开课编号=? AND 学号=?",key,user.id),
            "已有成绩或补考重修记录，不能退课。");
        changed(db.update("DELETE FROM 选课情况 WHERE 开课编号=? AND 学号=? AND 成绩 IS NULL",key,user.id));
        db.audit(user,"退课",key,k.s("课程编号"));
        return "退课成功，名额已释放。";
    }
    String cancel(String key,int version) throws SQLException {
        Row sem=sectionTerm(db,key,true);
        Row k=lockSection(key);
        allow(k.s("任课教师编号").equals(user.id));
        require(sem.yes("可选") && "正常".equals(k.s("状态")),"仅可在本学期选课期内取消开课。");
        require(!db.exists("SELECT 1 FROM 选课情况 WHERE 开课编号=?",key) &&
                !db.exists("SELECT 1 FROM 考试记录 WHERE 开课编号=?",key),
                "该教学班已有学生或考试记录，不能取消。");
        changed(db.update("UPDATE 开课情况 SET 状态='停开',版本=版本+1 WHERE 开课编号=? AND 任课教师编号=? AND 版本=?",key,user.id,version));
        db.audit(user,"取消开课",key,k.s("课程编号"));
        return "已停开，记录已保留。";
    }
    private Integer[] slots(Input in, String key,String teacher,String year,int term) throws SQLException {
        if(in.get("day").isEmpty() && in.get("first").isEmpty() && in.get("last").isEmpty()) return new Integer[]{null,null,null};
        int day=in.integer("day",1,7), first=in.integer("first",1,14),last=in.integer("last",first,14);
        require(!db.exists("SELECT 1 FROM 开课情况 WHERE 开课学年=? AND 开课学期=? AND 任课教师编号=? AND 开课编号<>? AND 状态='正常'"
            +" AND 周几=? AND 起始节<=? AND 结束节>=?",year,term,teacher,key,day,last,first),"该教师同一时段已有其他课程。");
        return new Integer[]{day,first,last};
    }
    String open(Input in) throws SQLException {
        String course=in.code("course",5);
        Row c=db.need("SELECT c.*,c.开课学期+0 期 FROM 课程 c JOIN 教师 t ON c.学院编号=t.学院编号 JOIN 学院 x ON c.学院编号=x.学院编号"
            +" WHERE t.教师编号=? AND c.课程编号=? AND c.在用=1 AND x.在用=1 FOR SHARE",user.id,course);
        String y=c.s("开课学年"); int t=c.n("期");
        Row sem=term(db,y,t,true);
        require(sem.yes("当前") && db.exists("SELECT 1 FROM 学期 WHERE 当前=1 AND NOW()<=选课截止"),"只能在当前学期选课截止前开课。");
        int capacity=in.integer("capacity",1,2000);
        Integer[] time=slots(in,"",user.id,y,t);
        Row existing=db.one("SELECT 开课编号,状态 FROM 开课情况 WHERE 课程编号=? AND 任课教师编号=? AND 开课学年=? AND 开课学期=? FOR UPDATE",course,user.id,y,t);
        String key;
        if(existing!=null){
            key=existing.s("开课编号");
            require("停开".equals(existing.s("状态")),"该课程本学期已开设。");
            changed(db.update("UPDATE 开课情况 SET 状态='正常',容量=?,周几=?,起始节=?,结束节=?,认定学分=?,版本=版本+1 WHERE 开课编号=? AND 状态='停开'",
                capacity,time[0],time[1],time[2],c.number("学分"),key));
        }else{
            key="K"+UUID.randomUUID().toString().replace("-","").substring(0,14).toUpperCase(java.util.Locale.ROOT);
            changed(db.update("INSERT INTO 开课情况(开课编号,课程编号,任课教师编号,开课学年,开课学期,认定学分,容量,周几,起始节,结束节) VALUES(?,?,?,?,?,?,?,?,?,?)",
                key,course,user.id,y,t,c.number("学分"),capacity,time[0],time[1],time[2]));
        }
        db.audit(user,"开课",key,course);
        return "教学班已开设。";
    }
    String configure(Input in) throws SQLException {
        String key=in.code("section",15);
        Row sem=sectionTerm(db,key,true);
        Row k=lockSection(key);
        int n=db.count("SELECT COUNT(*) FROM 选课情况 WHERE 开课编号=?",key);
        require("正常".equals(k.s("状态")),"仅可维护正常开设的教学班。");
        int version=in.version();
        if("archive".equals(in.get("action"))){
            require(!sem.yes("当前") && !sem.yes("可录"),"请在切换学期且录分结束后归档。");
            require(!db.exists("SELECT 1 FROM 选课情况 WHERE 开课编号=? AND 成绩 IS NULL",key),"仍有成绩未录入，不能归档。");
            changed(db.update("UPDATE 开课情况 SET 状态='归档',版本=版本+1 WHERE 开课编号=? AND 版本=?",key,version));
            db.audit(user,"归档教学班",key,"保留全部历史记录");
            return "教学班已归档。";
        }
        int capacity=in.integer("capacity",1,2000);
        require(capacity>=n,"容量不能小于已选人数。");
        Integer[] time=slots(in,key,k.s("任课教师编号"),k.s("开课学年"),k.n("期"));
        if(time[0]!=null && n>0){
            require(!db.exists("SELECT 1 FROM 选课情况 a JOIN 选课情况 b ON a.学号=b.学号 AND a.开课学年=b.开课学年 AND a.开课学期=b.开课学期"
                +" JOIN 开课情况 o ON b.开课编号=o.开课编号 WHERE a.开课编号=? AND b.开课编号<>? AND o.周几=? AND o.起始节<=? AND o.结束节>=?",
                key,key,time[0],time[2],time[1]),"新时段与已选学生的课表冲突。");
        }
        changed(db.update("UPDATE 开课情况 SET 容量=?,周几=?,起始节=?,结束节=?,版本=版本+1 WHERE 开课编号=? AND 版本=?",capacity,time[0],time[1],time[2],key,version));
        db.audit(user,"调整教学班",key,"容量 "+capacity);
        return "教学班已更新。";
    }
}

package studentCurriculum;

import java.time.LocalDateTime;
import java.sql.SQLException;
import java.util.*;
import static studentCurriculum.Problem.*;
import studentCurriculum.Db.Row;

/** Administrative mutations. All identifiers in SQL come from fixed server-side mappings. */
final class AdminService {
    private final Db db;
    private final Account user;
    private final Input in;

    AdminService(Db db,Account u,Input in){this.db=db;user=u;this.in=in;}
    private void active(String table,String key,String value) throws SQLException {
        require(db.exists("SELECT 1 FROM "+table+" WHERE "+key+"=? AND 在用=1 FOR SHARE",value),"关联记录不存在或已停用。");
    }
    String status(String kind) throws SQLException {
        String table,column;
        switch(kind){
            case "AdmSDelete":table="学生";column="学号";break;
            case "AdmTDelete":table="教师";column="教师编号";break;
            case "AdmCDelete":table="课程";column="课程编号";break;
            case "AdmCollegeDelete":table="学院";column="学院编号";break;
            case "AdmMajorDelete":table="专业";column="专业编号";break;
            default:throw new Problem(403,"未支持的操作。");
        }
        String id=in.code("id",12);
        boolean enable=in.choice("action","disable","enable").equals("enable");
        Row r=db.need("SELECT 在用 FROM "+table+" WHERE "+column+"=? FOR UPDATE",id);
        require(enable!=r.yes("在用"),"记录状态已变化，请刷新。");
        if(!enable){
            if(table.equals("学院")){
                require(!db.exists("SELECT 1 FROM 专业 WHERE 学院编号=? AND 在用 UNION ALL SELECT 1 FROM 教师 WHERE 学院编号=? AND 在用 UNION ALL SELECT 1 FROM 课程 WHERE 学院编号=? AND 在用",id,id,id),
                    "学院下仍有在用的专业、教师或课程，请先调整归属。");
            }else if(table.equals("专业")){
                require(!db.exists("SELECT 1 FROM 班级 WHERE 专业编号=?",id),"该专业下仍有班级，请先调整。");
            }else if(table.equals("教师") || table.equals("课程")){
                String field=table.equals("教师")?"任课教师编号":"课程编号";
                require(!db.exists("SELECT 1 FROM 开课情况 k JOIN 学期 q ON k.开课学年=q.学年 AND k.开课学期=q.学期 WHERE k."+field+
                    "=? AND k.状态='正常' AND (q.当前=1 OR q.录分截止>=NOW()) AND EXISTS(SELECT 1 FROM 选课情况 s WHERE s.开课编号=k.开课编号)",id),
                    "仍有在读教学班，请先完成教学工作再停用。");
            }
        }else if(!table.equals("学院")&&!table.equals("学生")){
            active("学院","学院编号",db.need("SELECT 学院编号 FROM "+table+" WHERE "+column+"=?",id).s("学院编号"));
        }
        boolean person=table.equals("教师")||table.equals("学生");
        changed(db.update("UPDATE "+table+" SET 在用=?"+(person?",密码版本=密码版本+1":"")+" WHERE "+column+"=? AND 在用=?",enable,id,!enable));
        db.audit(user,(enable?"恢复":"停用")+table,id,"保留原记录");
        return enable?"已恢复使用。":"已停用，历史记录已保留。";
    }
    String teacher(boolean add) throws SQLException {
        String id=in.code("id",5),name=in.text("name",20),sex=in.choice("sex","男","女"),rank=in.text("rank",10),
            phone=in.text("phone",20),college=in.code("college",6);
        require(id.matches("T[0-9]{4}"),"教师编号格式为 T 加四位数字。");
        active("学院","学院编号",college);
        int age=in.integer("age",1,120);
        if(add){
            changed(db.update("INSERT INTO 教师(教师编号,姓名,性别,年龄,职称,电话,学院编号,登录密码) VALUES(?,?,?,?,?,?,?,?)",
                id,name,sex,age,rank,phone,college,Passwords.hash(in.newPassword())));
        }else{
            changed(db.update("UPDATE 教师 SET 姓名=?,性别=?,年龄=?,职称=?,电话=?,学院编号=? WHERE 教师编号=? AND 在用=1",name,sex,age,rank,phone,college,id));
        }
        return saved("教师",id,add);
    }
    String student(boolean add) throws SQLException {
        String id=in.code("id",12),name=in.text("name",20),sex=in.choice("sex","男","女"),place=in.text("place",20),
            cls=in.code("class",4),card=in.optional("card",18),unit=in.optional("unit",60);
        int age=in.integer("age",1,120);
        require(id.matches("[0-9]{12}"),"学号应为 12 位数字。");
        require(card==null || card.matches("[0-9]{17}[0-9Xx]"),"身份证号应为 18 位，或留空。");
        if(card!=null){
            card=card.toUpperCase(java.util.Locale.ROOT);
            require(!db.exists("SELECT 1 FROM 学生 WHERE 身份证号=? AND 学号<>?",card,id),"该身份证号已由其他学生使用。");
        }
        Row r=db.need("SELECT p.专业编号,x.学院名称 FROM 班级 b JOIN 专业 p USING(专业编号) JOIN 学院 x USING(学院编号) WHERE b.班级编号=? AND p.在用 AND x.在用 FOR SHARE",cls);
        if(unit==null) unit=r.s("学院名称");
        if(add){
            changed(db.update("INSERT INTO 学生(学号,姓名,性别,年龄,生源所在地,班级编号,单位,身份证号,专业编号,登录密码) VALUES(?,?,?,?,?,?,?,?,?,?)",
                id,name,sex,age,place,cls,unit,card,r.s("专业编号"),Passwords.hash(in.newPassword())));
        }else{
            // An explicitly cleared field removes the value. An omitted field keeps it.
            changed(db.update("UPDATE 学生 SET 姓名=?,性别=?,年龄=?,生源所在地=?,班级编号=?,单位=?,身份证号=IF(?,?,身份证号),专业编号=? WHERE 学号=? AND 在用=1",
                name,sex,age,place,cls,unit,in.all("card").length>0,card,r.s("专业编号"),id));
        }
        return saved("学生",id,add);
    }
    String course(boolean add) throws SQLException {
        String id=in.code("id",5),name=in.text("name",20),college=in.code("college",6);
        String yr=in.year();int t=in.term();
        require(id.length()==5,"课程编号应为 5 位。");
        active("学院","学院编号",college);
        EnrollmentService.term(db,yr,t,false);
        int hours=in.integer("hours",1,5000);
        boolean exam=in.choice("exam","考试","考查").equals("考查");
        java.math.BigDecimal credits=in.number("credit",2,"0.01","999");
        if(add) changed(db.update("INSERT INTO 课程(课程编号,课程名称,学时,考试或考查,学分,开课学年,开课学期,学院编号) VALUES(?,?,?,?,?,?,?,?)",
            id,name,hours,exam,credits,yr,t,college));
        else changed(db.update("UPDATE 课程 SET 课程名称=?,学时=?,考试或考查=?,学分=?,开课学年=?,开课学期=?,学院编号=? WHERE 课程编号=? AND 在用=1",
            name,hours,exam,credits,yr,t,college,id));
        return saved("课程",id,add);
    }
    String college(boolean add) throws SQLException {
        String id=in.code("id",6),name=in.text("name",40),phone=in.optional("phone",20),location=in.optional("address",60);
        if(add)changed(db.update("INSERT INTO 学院(学院编号,学院名称,联系电话,办公地点) VALUES(?,?,?,?)",id,name,phone,location));
        else changed(db.update("UPDATE 学院 SET 学院名称=?,联系电话=?,办公地点=? WHERE 学院编号=? AND 在用=1",name,phone,location,id));
        return saved("学院",id,add);
    }
    String addClass() throws SQLException {
        String id=in.code("id",4),name=in.text("name",20),major=in.code("major",8);
        active("专业","专业编号",major);
        changed(db.update("INSERT INTO 班级(班级编号,班级名称,专业编号) VALUES(?,?,?)",id,name,major));
        return saved("班级",id,true);
    }
    String major(boolean add) throws SQLException {
        String id=in.code("id",8),name=in.text("name",40),direction=in.text("direction",60),college=in.code("college",6);
        active("学院","学院编号",college);
        if(add)changed(db.update("INSERT INTO 专业(专业编号,专业名称,专业方向,学院编号) VALUES(?,?,?,?)",id,name,direction,college));
        else changed(db.update("UPDATE 专业 SET 专业名称=?,专业方向=?,学院编号=? WHERE 专业编号=? AND 在用=1",name,direction,college,id));
        return saved("专业",id,add);
    }
    String reward(String action) throws SQLException {
        int id=action.equals("create")?0:in.integer("id",1,Integer.MAX_VALUE);
        if(action.equals("void")){
            changed(db.update("UPDATE 奖惩记录 SET 有效=0,版本=版本+1 WHERE 记录编号=? AND 版本=? AND 有效=1",id,in.version()));
            db.audit(user,"作废奖惩",String.valueOf(id),in.text("reason",120));
            return "奖惩记录已作废。";
        }
        String type=in.choice("type","奖励","处分"),name=in.text("name",80),level=in.optional("level",30),date=in.date("date"),note=in.optional("note",255);
        String student=in.code("student",12);
        active("学生","学号",student);
        if(id==0)changed(db.update("INSERT INTO 奖惩记录(学号,类型,名称,级别,记录日期,说明,登记人) VALUES(?,?,?,?,?,?,?)",student,type,name,level,date,note,user.id));
        else changed(db.update("UPDATE 奖惩记录 SET 类型=?,名称=?,级别=?,记录日期=?,说明=?,登记人=?,版本=版本+1 WHERE 记录编号=? AND 版本=? AND 学号=? AND 有效=1",
            type,name,level,date,note,user.id,id,in.version(),student));
        return saved("奖惩",student,id==0);
    }
    String administrator() throws SQLException {
        String id=in.code("id",4);
        require(id.matches("A[0-9]{3}"),"管理员编号格式为 A 加三位数字。");
        changed(db.update("INSERT INTO 管理员(管理员编号,登录密码) VALUES(?,?)",id,Passwords.hash(in.newPassword())));
        return saved("管理员",id,true);
    }
    String semester() throws SQLException {
        String year=in.year();int term=in.term();
        String label=year+" "+in.get("term");
        String action=in.choice("action","create","edit","current");
        db.rows("SELECT 学年 FROM 学期 ORDER BY 学年,学期 FOR UPDATE");
        if("current".equals(action)){
            db.need("SELECT 学年 FROM 学期 WHERE 学年=? AND 学期=?",year,term);
            db.update("UPDATE 学期 SET 当前=0 WHERE 当前=1");
            changed(db.update("UPDATE 学期 SET 当前=1 WHERE 学年=? AND 学期=?",year,term));
            db.audit(user,"切换当前学期",label,"");
            return "当前学期已切换到 "+label+"。";
        }
        LocalDateTime start=in.dateTime("starts"),end=in.dateTime("ends"),drop=in.dateTime("drop"),grade=in.dateTime("grades");
        require(end.isAfter(start) && !drop.isBefore(start) && !grade.isBefore(end) && !grade.isBefore(drop),"请检查起止顺序。录分截止不能早于选课或退课截止。");
        int cap=in.integer("capacity",1,2000);
        java.math.BigDecimal limit=in.number("limit",2,"0.01","999");
        if("create".equals(action))changed(db.update("INSERT INTO 学期(学年,学期,选课开始,选课截止,退课截止,录分截止,学分上限,默认容量) VALUES(?,?,?,?,?,?,?,?)",
            year,term,start,end,drop,grade,limit,cap));
        else{
            require(!db.exists("SELECT 1 FROM 选课情况 s JOIN 开课情况 k USING(开课编号) WHERE s.开课学年=? AND s.开课学期=? GROUP BY s.学号 HAVING SUM(k.认定学分)>?",year,term,limit),"学分上限低于已选学生的实际学分。");
            changed(db.update("UPDATE 学期 SET 选课开始=?,选课截止=?,退课截止=?,录分截止=?,学分上限=?,默认容量=? WHERE 学年=? AND 学期=?",
                start,end,drop,grade,limit,cap,year,term));
        }
        return saved("学期",label,action.equals("create"));
    }
    private String saved(String type,String id,boolean add) throws SQLException {
        db.audit(user,(add?"新增":"编辑")+type,id,""); return type+"信息已保存。";
    }
}

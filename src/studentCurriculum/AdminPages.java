package studentCurriculum;

import java.sql.SQLException;
import java.time.LocalDate;
import java.util.*;
import studentCurriculum.Db.Row;
import static studentCurriculum.Page.*;

final class AdminPages {
    private final Page p;
    private final Db db;
    private final Row blank=new Row();
    private List<Row> colleges,classes,students;
    AdminPages(Page page){p=page;db=p.db;}
    private String identifier(Row row,String name,int max){
        return row==blank?text("id",name,"",max):hidden("id",row.s(name))+hint(name+" "+row.s(name));
    }
    private String status(Row r,String path,String key){
        boolean live=r.yes("在用"); String verb=live?"停用":"恢复";
        return p.button(path,verb,hidden("id",r.s(key))+hidden("action",live?"disable":"enable"),
            "确认"+verb+" "+r.s(key)+"？相关历史记录会保留。");
    }
    private String person(Row r,boolean teacher){
        String fields=identifier(r,teacher?"教师编号":"学号",teacher?5:12)+text("name","姓名",r.s("姓名"),20)
            +select("sex","性别",r.s("性别"),"男","女")+numeric("age","年龄",r.s("年龄"),1,120);
        if(teacher){
            fields+=text("rank","职称",r.s("职称"),10)+text("phone","电话",r.s("电话"),20)
                +options("college","学院",r.s("学院编号"),colleges,null);
        }else{
            fields+=options("class","班级",r.s("班级编号"),classes,null)+text("place","生源所在地",r.s("生源所在地"),20)
                +opt("unit","单位（留空跟随学院）",r.s("单位"),60)
                +field("card",r.s("身份证号").isEmpty()?"身份证号（选填）":"身份证号（清空可移除）",r.s("身份证号"),"text",
                    "maxlength='18' pattern='[0-9]{17}[0-9Xx]' autocomplete='off' title='请输入 18 位身份证号，末位可以是 X'");
        }
        return fields+(r==blank?newPasswords()+hint("首次登录必须修改此初始密码。"):"");
    }
    private String course(Row r){
        return identifier(r,"课程编号",5)+text("name","课程名称",r.s("课程名称"),20)
            +options("college","学院",r.s("学院编号"),colleges,null)+numeric("hours","学时",r.s("学时"),1,5000)
            +field("credit","学分",r.s("学分"),"number","min='0.01' max='999' step='0.01' required")
            +select("exam","考核方式",r.s("考核方式"),"考试","考查")
            +numeric("year","开课学年",r.s("学年"),1900,2200)+select("term","开课学期",r.s("学期"),"上学期","下学期")
            +hint("请使用学期管理中已有的学年和学期。新学分仅用于以后开设的教学班。");
    }
    private String college(Row r){
        return identifier(r,"学院编号",6)+text("name","学院名称",r.s("学院名称"),40)
            +opt("phone","联系电话",r.s("联系电话"),20)+opt("address","办公地点",r.s("办公地点"),60);
    }
    private String major(Row r){
        return identifier(r,"专业编号",8)+text("name","专业名称",r.s("专业名称"),40)
            +text("direction","专业方向",r.s("专业方向"),60)+options("college","所属学院",r.s("学院编号"),colleges,null);
    }
    private String semester(Row row){
        String s=row==blank?hidden("action","create")+numeric("year","学年","",1900,2200)+select("term","学期","上学期","上学期","下学期"):
            hidden("action","edit")+hidden("year",row.s("学年"))+hidden("term",row.s("学期名"));
        String[] keys={"starts","ends","drop","grades"},labels={"选课开始","选课截止","退课截止","录分截止"};
        for(int i=0;i<keys.length;i++)s+=field(keys[i],labels[i],row.s(labels[i]).replace(' ','T'),"datetime-local","required step='1'");
        return s+numeric("capacity","默认容量",row==blank?"50":row.s("默认容量"),1,2000)
            +field("limit","学分上限",row==blank?"30":row.s("学分上限"),"number","required min='0.01' max='999' step='0.01'");
    }
    private String reward(Row r){
        return (r==blank?options("student","学生","",students,null):hidden("student",r.s("学号"))+hidden("id",r.s("记录编号"))+hidden("version",r.s("版本"))+hint(r.s("学号")+" · "+r.s("姓名")))
            +select("type","类型",r.s("类型"),"奖励","处分")+text("name","名称",r.s("名称"),80)
            +opt("level","级别",r.s("级别"),30)+field("date","记录日期",r==blank?LocalDate.now():r.s("记录日期"),"date","required")
            +opt("note","说明",r.s("说明"),255);
    }
    private String undo(Row r,String action){
        return p.dialog("作废","作废记录 · "+r.s("姓名"),action,hidden("id",r.s("记录编号"))+hidden("version",r.s("版本"))
            +text("reason","作废原因","",120)+hint("原记录保留在数据库中，作废后不再计入报表。"));
    }
    private static String resitGrade(Row r){
        return field("grade","登记成绩（留空待安排）",r.s("登记成绩"),"number","min='0' max='100' step='0.001'")
            +opt("note","备注",r.s("备注"),255)+hint("状态由成绩自动生成，最终成绩取历次有效分数的最高值。");
    }
    private void resits() throws SQLException {
        p.heading("补考重修","从真实的不及格记录登记。作废、更正和登记会同时更新学生学分。");
        p.filters(p.search());
        List<Row> candidates=db.rows("SELECT v.学号,v.开课编号,CONCAT(s.姓名,' · ',v.学号,' · ',c.课程名称,' · ',v.开课学年,IF(v.开课学期,'上','下'),' · ',v.成绩,' 分') label"
            +" FROM 有效成绩 v JOIN 学生 s USING(学号) JOIN 课程 c USING(课程编号)"
            +" WHERE v.成绩<60 AND NOT EXISTS(SELECT 1 FROM 补考重修记录 m WHERE m.开课编号=v.开课编号 AND m.学号=v.学号 AND m.有效 AND m.状态='待安排')"
            +" ORDER BY v.开课学年 DESC,v.学号");
        StringBuilder pairs=new StringBuilder("<label class='wide'>待处理的不及格记录<select name='pair' required>");
        for(Row r:candidates)pairs.append(option(r.s("学号")+"|"+r.s("开课编号"),r.s("label"),""));
        pairs.append("</select></label>");
        p.pageAction=candidates.isEmpty()?badge("暂无待登记记录",false):p.dialog("登记补考重修","登记补考重修","AdmMakeupRetakeAdd",
            pairs+select("type","类型","补考","补考","重修")+field("date","登记日期",LocalDate.now(),"date","required")+resitGrade(blank));
        p.table(p.paged("SELECT m.记录编号,m.版本,m.学号,s.姓名,k.课程名称,k.开课学年 学年,k.学期名 学期,m.类型,m.原成绩,m.登记成绩,v.成绩 最终成绩,m.状态,m.登记日期,m.备注"
            +" FROM 补考重修记录 m JOIN 学生 s USING(学号) JOIN 教学班信息 k USING(开课编号) JOIN 有效成绩 v ON v.开课编号=m.开课编号 AND v.学号=m.学号"
            +" WHERE m.有效 AND CONCAT(m.学号,s.姓名,k.课程名称,m.状态) LIKE ? ESCAPE '!' ORDER BY m.登记日期 DESC,m.记录编号 DESC",p.pattern()),
            "学生组合,课程名称,学期组合,类型,原成绩,登记成绩,最终成绩,状态,登记日期,备注",r->p.dialog("编辑","录入成绩 · "+r.s("姓名"),"AdmMakeupRetakeChange",
                hidden("id",r.s("记录编号"))+hidden("version",r.s("版本"))+resitGrade(r))+undo(r,"AdmMakeupRetakeDelete"));
    }
    void show() throws SQLException {
        String live="IF(在用=1,'在用','已停用') 状态";
        if(Arrays.asList("AdmTeacher","AdmCourse","AdmCollegeMajor").contains(p.path))
            colleges=db.rows("SELECT 学院编号 id,学院名称 label FROM 学院 WHERE 在用 ORDER BY 学院编号");
        String state=p.in.get("state");
        String active=state.isEmpty()?"":state.equals("在用")?"=1 AND ":"=0 AND ";
        switch(p.path){
        case "AdmTeacher":
            p.heading("教师管理","维护教师档案和学院归属。停用后保留历史课程与成绩。");
            p.pageAction=p.dialog("新增教师","新增教师","AdmTAdd",person(blank,true));
            p.filters(p.search(),p.tabs("全部教师","在用","已停用"));
            p.table(p.paged("SELECT t.教师编号,t.姓名,t.性别,t.年龄,t.职称,t.电话,t.学院编号,x.学院名称,t.在用,IF(t.在用,'在用','已停用') 状态 FROM 教师 t JOIN 学院 x USING(学院编号)"
                +" WHERE "+(active.isEmpty()?"":"t.在用"+active)+"CONCAT(t.教师编号,t.姓名,x.学院名称,t.职称) LIKE ? ESCAPE '!' ORDER BY t.教师编号",p.pattern()),
                "教师编号,姓名,性别,年龄,职称,电话,学院名称,状态",r->(r.yes("在用")?p.dialog("编辑","编辑教师","AdmTChange",person(r,true)):"")+status(r,"AdmTDelete","教师编号"));break;
        case "AdmStudent":
            p.heading("学生管理","学生专业随班级自动更新。停用账号后，学籍和选课记录仍会保留。");
            classes=db.rows("SELECT b.班级编号 id,CONCAT(b.班级名称,' · ',b.班级编号) label FROM 班级 b JOIN 专业 m USING(专业编号) WHERE m.在用 ORDER BY id");
            p.pageAction=p.dialog("新增学生","新增学生","AdmSAdd",person(blank,false));
            p.filters(p.search(),p.tabs("全部学生","在用","已停用"));
            p.table(p.paged("SELECT v.学号,v.姓名,v.性别,v.年龄,v.单位,v.专业名称,v.学院名称,v.班级名称,v.班级编号,v.生源所在地,v.已修学分总数 已修学分,"
                +"v.身份证号,s.在用,IF(s.在用,'在用','已停用') 状态"
                +" FROM 学生扩展信息查询 v JOIN 学生 s USING(学号) WHERE "+(active.isEmpty()?"":"s.在用"+active)+"CONCAT_WS(' ',v.学号,v.姓名,v.班级名称,v.专业名称,v.学院名称,v.身份证号) LIKE ? ESCAPE '!' ORDER BY v.学号",p.pattern()),
                "学生组合,性别年龄,专业组合,班级名称,已修学分,生源所在地,单位,身份证号,状态",r->(r.yes("在用")?p.dialog("编辑","编辑学生","StuSChange",person(r,false)):"")+status(r,"AdmSDelete","学号"));break;
        case "AdmCourse":
            p.heading("课程管理","设置下一次开课计划。已开教学班保留开课时认定的学分。");
            blank.put("学年",p.current().s("学年"));blank.put("学期",p.current().s("学期名"));
            p.pageAction=p.dialog("新增课程","新增课程","AdmCAdd",course(blank));
            p.filters(p.search(),p.tabs("全部课程","在用","已停用"));
            p.table(p.paged("SELECT c.课程编号,c.课程名称,c.学时,c.学分,c.开课学年 学年,IF(c.开课学期,'上学期','下学期') 学期,IF(c.考试或考查,'考查','考试') 考核方式,"
                +"c.学院编号,x.学院名称,c.在用,IF(c.在用,'在用','已停用') 状态 FROM 课程 c JOIN 学院 x USING(学院编号) WHERE "+(active.isEmpty()?"":"c.在用"+active)+"CONCAT(c.课程编号,c.课程名称,x.学院名称) LIKE ? ESCAPE '!' ORDER BY c.课程编号",p.pattern()),
                "课程组合,学院名称,学分,学时,考核方式,学期组合,状态",r->(r.yes("在用")?p.dialog("编辑","编辑课程","AdmCChange",course(r)):"")+status(r,"AdmCDelete","课程编号"));break;
        case "AdmCollegeMajor":
            p.heading("学院与专业","依次建立学院、专业和班级。每名学生的专业由所在班级确定。");
            p.bar("学院",p.dialog("新增学院","新增学院","AdmCollegeAdd",college(blank)));
            p.table(db.rows("SELECT 学院编号,学院名称,联系电话,办公地点,在用,"+live+" FROM 学院 ORDER BY 学院编号"),
                "学院编号,学院名称,联系电话,办公地点,状态",r->(r.yes("在用")?p.dialog("编辑","编辑学院","AdmCollegeChange",college(r)):"")+status(r,"AdmCollegeDelete","学院编号"));
            p.bar("专业",p.dialog("新增专业","新增专业","AdmMajorAdd",major(blank)));
            p.table(db.rows("SELECT m.专业编号,m.专业名称,m.专业方向,m.学院编号,x.学院名称,m.在用,IF(m.在用,'在用','已停用') 状态 FROM 专业 m JOIN 学院 x USING(学院编号) ORDER BY m.专业编号"),
                "专业编号,专业名称,专业方向,学院名称,状态",r->(r.yes("在用")?p.dialog("编辑","编辑专业","AdmMajorChange",major(r)):"")+status(r,"AdmMajorDelete","专业编号"));
            List<Row> majors=db.rows("SELECT m.专业编号 id,CONCAT(x.学院名称,' · ',m.专业名称,' · ',m.专业编号) label FROM 专业 m JOIN 学院 x USING(学院编号) WHERE m.在用 AND x.在用 ORDER BY id");
            p.bar("班级",p.dialog("新增班级","新增班级","AdmClassAdd",text("id","班级编号","",4)+text("name","班级名称","",20)
                +options("major","所属专业","",majors,null)));
            p.table(db.rows("SELECT b.班级编号,b.班级名称,m.专业名称,x.学院名称 FROM 班级 b JOIN 专业 m USING(专业编号) JOIN 学院 x USING(学院编号) ORDER BY b.班级编号"),
                "班级编号,班级名称,专业名称,学院名称");break;
        case "AdmRewardPunishment":
            p.heading("奖惩管理","登记人由系统记录，作废需填写原因。");
            students=db.rows("SELECT 学号 id,CONCAT(学号,' · ',姓名) label FROM 学生 WHERE 在用 ORDER BY 学号");
            p.pageAction=p.dialog("新增奖惩","新增奖惩","AdmRewardPunishmentAdd",reward(blank));
            p.filters(p.search());
            p.table(p.paged("SELECT r.*,s.姓名 FROM 奖惩记录 r JOIN 学生 s USING(学号) WHERE r.有效 AND CONCAT(r.学号,s.姓名,r.类型,r.名称) LIKE ? ESCAPE '!'"
                +" ORDER BY r.记录日期 DESC,r.记录编号 DESC",p.pattern()),"学号,姓名,类型,名称,级别,记录日期,说明,登记人",
                r->p.dialog("编辑","编辑奖惩","AdmRewardPunishmentChange",reward(r))+undo(r,"AdmRewardPunishmentDelete"));break;
        case "AdmMakeupRetake":resits();break;
        case "AdmAdmin":
            p.heading("管理员账号","新账号首次登录需更改初始密码。");
            p.pageAction=p.dialog("新增管理员","新增管理员","AdmAdminAdd",text("id","管理员编号（A 加三位数字）","",4)+newPasswords());
            p.table(db.rows("SELECT 管理员编号,IF(需改密,'待首次改密','正常') 状态 FROM 管理员 ORDER BY 管理员编号"),"管理员编号,状态");break;
        case "AdmTerm":
            p.heading("学期管理","只有当前学期可选退课。各学期独立设置成绩登记期限，时间按北京时间计算。");
            p.pageAction=p.dialog("新增学期","新增学期",p.path,semester(blank));
            p.table(db.rows("SELECT 学年,IF(学期,'上学期','下学期') 学期名,IF(当前,'当前学期','其他学期') 当前,选课开始,选课截止,退课截止,录分截止,学分上限,默认容量 FROM 学期 ORDER BY 学年 DESC,学期 DESC"),
                "学年,学期名,当前,选课开始,选课截止,退课截止,录分截止,学分上限,默认容量",r->p.dialog("设置",r.s("学年")+r.s("学期名"),p.path,semester(r))
                  +("当前学期".equals(r.s("当前"))?"":p.button(p.path,"设为当前",hidden("year",r.s("学年"))+hidden("term",r.s("学期名"))+hidden("action","current"),"切换后原学期停止选退课，确认切换？")));break;
        case "AdmSection":
            p.heading("教学班管理","设置容量和每周上课时段。归档后教学班只读，成绩和选课记录保留。");
            p.filters(p.search(),p.tabs("全部教学班","正常","归档","停开"));
            p.table(p.paged("SELECT *,开课学年 学年,学期名 学期,认定学分 学分 FROM 教学班信息 WHERE (?='' OR 状态=?) AND CONCAT(开课编号,课程名称,任课教师,开课学年) LIKE ? ESCAPE '!' ORDER BY 开课学年 DESC,开课学期 DESC,开课编号",state,state,p.pattern()),
                "教学班组合,任课教师,学期组合,上课时间,人数,容量,余量,学分,状态",r->{
                    if(!"正常".equals(r.s("状态")))return "";
                    String ids=hidden("section",r.s("开课编号"))+hidden("version",r.s("版本"));
                    return p.dialog("排课与容量",r.s("课程名称")+" · "+r.s("任课教师"),p.path,ids+hidden("action","configure")
                        +TeacherPages.scheduleFields(r.s("容量"),r.s("周几"),r.s("起始节"),r.s("结束节")))
                        +p.button(p.path,"归档",ids+hidden("action","archive"),"归档后将锁定此教学班的原始成绩。确定继续？");
                });break;
        case "AdmAudit":
            p.heading("操作记录","保留账号、教务与成绩变动记录，按时间倒序展示。");
            p.filters(p.search());
            p.table(p.paged("SELECT 时间,CASE 角色 WHEN 'ADMIN' THEN '管理员' WHEN 'TEACHER' THEN '教师' ELSE '学生' END 身份,操作人,操作,对象,说明 FROM 操作日志"
                +" WHERE CONCAT(操作人,操作,对象) LIKE ? ESCAPE '!' ORDER BY 流水号 DESC",p.pattern()),"时间,身份,操作人,操作,对象,说明");break;
        default:throw new Problem(404,"页面不存在。");
        }
    }
}

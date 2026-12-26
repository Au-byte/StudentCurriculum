package studentCurriculum;

import java.sql.SQLException;
import java.util.List;
import studentCurriculum.Db.Row;
import static studentCurriculum.Page.*;

/** Read-only, role-scoped home. Links never grant access to their targets. */
final class Workspace {
    private final Page p;
    private final Db db;
    private final Account user;
    private final boolean admin, teacher, student;
    private final Row term;
    private final StringBuilder stats=new StringBuilder();
    Workspace(Page page) throws SQLException {
        p=page;db=p.db;user=p.actor;term=p.current();
        admin="ADMIN".equals(user.role);teacher="TEACHER".equals(user.role);student="STUDENT".equals(user.role);
    }
    private String linkTo(String permission,String href,String text){
        return user.has(permission)?"<a href='"+e(href)+"'>"+e(text)+icon("right")+"</a>":"";
    }
    void show() throws SQLException {
        p.heading("工作台","");
        String who=admin?"管理员 "+user.name:user.name+(teacher?"老师":"同学");
        String cta=admin?linkTo("TERM_MANAGE","AdmSection","管理教学班"):
            teacher?linkTo("GRADE_INPUT","TeaIn","录入成绩"):linkTo("COURSE_SELECT",term.yes("开放")?"StuChoose":"StuCourse",term.yes("开放")?"前往选课":"我的课程");
        String message=term.yes("开放")?"正在选课，"+date("选课截止")+" 截止":"当前不在选课时段";
        p.add("<section class='welcome'><div><h1>你好，"+e(who)+"</h1><p>"+e(p.termLabel())+"<span>·</span>"+e(message)+"</p>"+cta+"</div></section>");
        if(admin)adminStats();
        else if(teacher)teacherStats();
        else studentStats();
        if(stats.length()>0)p.add("<section class='metrics' aria-label='数据概览'>"+stats+"</section>");
        p.add("<div class='board-grid'><div class='board-main'>");
        boolean scheduleAllowed=admin?user.has("TERM_MANAGE"):teacher?user.has("TEACH"):user.has("COURSE_SELECT");
        if(scheduleAllowed)schedule();
        if(teacher&&scheduleAllowed)gradeBooks();
        if(!scheduleAllowed||student)shortcuts();
        p.add("</div><div class='board-side'>");
        if(student||admin&&user.has("REPORT_VIEW")||teacher&&user.has("TEACH"))progress();
        dates();
        p.add("</div></div>");
    }
    private String date(String key){
        String value=term.s(key);
        return value.endsWith(":00")?value.substring(0,value.length()-3):value;
    }
    private void stat(String permission,String href,String symbol,String title,String number){
        String element=user.has(permission)?"a":"div";
        stats.append("<"+element+("a".equals(element)?" href='"+e(href)+"'":"")+">"
            +"<span class='metric-icon'>"+icon(symbol)+"</span><div><span>"+e(title)+"</span><strong>"+e(number)
            +"</strong></div>"+("a".equals(element)?icon("right"):"")+"</"+element+">");
    }
    private void adminStats() throws SQLException {
        if(user.has("STUDENT_MANAGE"))stat("STUDENT_MANAGE","AdmStudent","cap","在读学生",""+db.count("SELECT COUNT(*) FROM 学生 WHERE 在用"));
        if(user.has("TEACHER_MANAGE"))stat("TEACHER_MANAGE","AdmTeacher","users","在职教师",""+db.count("SELECT COUNT(*) FROM 教师 WHERE 在用"));
        if(user.has("COURSE_MANAGE"))stat("COURSE_MANAGE","AdmCourse","book","在用课程",""+db.count("SELECT COUNT(*) FROM 课程 WHERE 在用"));
        if(user.has("TERM_MANAGE"))stat("TERM_MANAGE","AdmSection","calendar","本学期教学班",""+db.count(
            "SELECT COUNT(*) FROM 开课情况 WHERE 开课学年=? AND 开课学期=? AND 状态='正常'",term.s("学年"),term.n("期")));
    }
    private void teacherStats() throws SQLException {
        if(!user.has("TEACH"))return;
        Row r=db.need("SELECT COUNT(DISTINCT k.开课编号) 教学班,COUNT(DISTINCT sc.学号) 学生,COUNT(sc.成绩) 录入,"
            +"COUNT(sc.学号)-COUNT(sc.成绩) 待录 FROM 开课情况 k LEFT JOIN 选课情况 sc USING(开课编号)"
            +" WHERE k.任课教师编号=? AND k.状态<>'停开'",user.id);
        stat("TEACH","TeaCourse","book","累计教学班",r.s("教学班"));
        stat("TEACH","TeaGpa","users","授课学生",r.s("学生"));
        stat("TEACH","TeaSingle","check","已录成绩",r.s("录入"));
        stat("GRADE_INPUT","TeaIn","clock","待录成绩",r.s("待录"));
    }
    private void studentStats() throws SQLException {
        if(user.has("COURSE_SELECT")){
            Row r=db.need("SELECT COUNT(*) 已选,COALESCE(SUM(k.认定学分),0) 学分 FROM 选课情况 sc JOIN 开课情况 k USING(开课编号)"
                +" WHERE sc.学号=? AND sc.开课学年=? AND sc.开课学期=?",user.id,term.s("学年"),term.n("期"));
            stat("COURSE_SELECT","StuCourse","book","本学期已选课程",r.s("已选"));
            stat("COURSE_SELECT","StuChoose","target","本学期已选学分",r.s("学分"));
        }
        Row r=db.need("SELECT 已修学分总数,均绩 FROM 学生 LEFT JOIN 均绩 USING(学号) WHERE 学号=?",user.id);
        stat("SELF","StuProfile","award","累计已修学分",r.s("已修学分总数"));
        stat("SELF","StuGrade","chart","平均学分绩点",r.s("均绩").isEmpty()?"—":r.s("均绩"));
    }
    private void shortcuts(){
        String links=student?linkTo("SELF","StuProfile","个人信息")+linkTo("SELF","StuGrade","成绩查询")
            +linkTo("REPORT_VIEW","StuReport","统计报表"):linkTo("SELF","SystemIntro","系统说明")+linkTo("SELF",user.passwordPath(),"修改密码");
        p.add("<section class='board-card quick'><h2>常用功能</h2><div>"+links+"</div></section>");
    }
    private void header(String title,String action){
        p.add("<div class='bar'><h2>"+e(title)+"</h2>"+action+"</div>");
    }
    private void schedule() throws SQLException {
        String sql="SELECT k.课程名称,k.任课教师,k.上课时间,k.周几,k.人数,k.容量,k.认定学分,k.开课编号 FROM 教学班信息 k"
            +(student?" JOIN 选课情况 sc ON k.开课编号=sc.开课编号":"")
            +" WHERE k.开课学年=? AND k.开课学期=? AND k.状态='正常'"+(student?" AND sc.学号=?":teacher?" AND k.任课教师编号=?":"")
            +" ORDER BY k.周几 IS NULL,k.周几,k.起始节,k.开课编号 LIMIT 8";
        Object[] args=admin?new Object[]{term.s("学年"),term.n("期")}:new Object[]{term.s("学年"),term.n("期"),user.id};
        List<Row> rows=db.rows(sql,args);
        if(student&&rows.isEmpty()){latestGrades();return;}
        String href=admin?"AdmSection":teacher?"TeaCourse":"StuCourse";
        p.add("<section class='board-card schedule'>");
        header(student?"我的周课表":"本学期教学安排",linkTo(admin?"TERM_MANAGE":teacher?"TEACH":"COURSE_SELECT",href,"查看全部"));
        if(rows.isEmpty())p.add(empty("本学期暂无教学安排。"));
        else{
            p.add("<ul class='agenda'>");
            for(Row r:rows){
                int day=r.n("周几");
                String label=day==0?"待定":"周"+"一二三四五六日".charAt(day-1);
                String time=r.s("上课时间");
                if(day>0&&time.startsWith(label))time=time.substring(2).trim();
                String detail=teacher?r.s("人数")+" / "+r.s("容量")+" 人":r.s("任课教师");
                String action=teacher?linkTo("GRADE_INPUT","TeaIn?section="+url(r.s("开课编号")),"成绩名单"):
                    student?e(r.s("认定学分"))+" 学分":e(r.s("人数"))+" / "+e(r.s("容量"))+" 人";
                p.add("<li><span class='weekday hue-"+((day+4)%5)+"'>"+label+"</span>"
                    +"<span class='course-name'>"+e(r.s("课程名称"))+"</span><span class='period'>"+icon("clock")+e(time)+"</span>"
                    +"<span class='tutor'>"+e(detail)+"</span><span class='load'>"+action+"</span></li>");
            }
            p.add("</ul>");
        }
        p.add("</section>");
    }
    private void gradeBooks() throws SQLException {
        List<Row> rows=db.rows("SELECT k.开课编号,k.课程名称,k.开课学年,k.学期名,k.人数,"
            +"(SELECT COUNT(sc.成绩) FROM 选课情况 sc WHERE sc.开课编号=k.开课编号) 已录,"
            +"CASE WHEN k.状态='归档' THEN '已归档' WHEN NOW()>q.录分截止 THEN '已截止'"
            +" WHEN NOW()<q.选课开始 THEN '未开始' ELSE '可录入' END 录分状态"
            +" FROM 教学班信息 k JOIN 学期 q ON k.开课学年=q.学年 AND k.开课学期=q.学期"
            +" WHERE k.任课教师编号=? AND k.人数>0 AND k.状态<>'停开'"
            +" ORDER BY (录分状态='可录入' AND k.人数>已录) DESC,k.开课学年 DESC,k.开课学期 DESC,k.开课编号 LIMIT 5",user.id);
        p.add("<section class='board-card'>");
        header("教学班录分进度",linkTo("TEACH","TeaCourse","任课课程"));
        if(rows.isEmpty())p.add(empty("学生选课后，这里会显示各班的录分进度。"));
        else{
            p.add("<ul class='grade-books'>");
            for(Row r:rows){
                int count=r.n("人数"),done=r.n("已录");
                boolean complete=done==count;
                String status=complete?"已录完":r.s("录分状态");
                p.add("<li><span class='pair'>"+e(r.s("课程名称"))+"<small>"+e(r.s("开课学年")+r.s("学期名"))+"</small></span>"
                    +"<span class='capacity'>已录 "+done+" / "+count+" 人<progress value='"+done+"' max='"+count+"' aria-label='已录 "+done+" 人'></progress></span>"
                    +badge(status,complete)+linkTo("GRADE_INPUT","TeaIn?section="+url(r.s("开课编号")),"查看名单")+"</li>");
            }
            p.add("</ul>");
        }
        p.add("</section>");
    }
    private void latestGrades() throws SQLException {
        List<Row> rows=db.rows("SELECT k.课程名称,k.开课学年,k.学期名,v.成绩 FROM 有效成绩 v JOIN 教学班信息 k USING(开课编号)"
            +" WHERE v.学号=? AND v.成绩 IS NOT NULL ORDER BY k.开课学年 DESC,k.开课学期 DESC,k.开课编号 LIMIT 4",user.id);
        p.add("<section class='board-card'>");
        header("我的周课表",linkTo("COURSE_SELECT","StuCourse","查看课程"));
        p.add("<p class='inline-note'>"+icon("calendar")+"本学期还没有课程安排。"+(term.yes("开放")?linkTo("COURSE_SELECT","StuChoose","去选课"):"")+"</p>");
        if(!rows.isEmpty()){
            header("最近成绩",linkTo("SELF","StuGrade","查看全部"));
            p.add("<ul class='results'>");
            for(Row r:rows)p.add("<li><span>"+e(r.s("课程名称"))+"</span><span>"+e(r.s("开课学年")+r.s("学期名"))+"</span><strong>"
                +e(r.s("成绩"))+" 分</strong>"+badge(r.number("成绩").intValue()>=60?"已通过":"未通过",r.number("成绩").intValue()>=60)+"</li>");
            p.add("</ul>");
        }else p.add(empty("选课后可在这里查看每周安排。"));
        p.add("</section>");
    }
    private void progress() throws SQLException {
        Row r=student?db.need("SELECT COUNT(*) 总数,COUNT(IF(成绩>=60,1,NULL)) 完成 FROM 计分课程 WHERE 学号=? AND 顺序=1",user.id):
            teacher?db.need("SELECT COUNT(*) 总数,COUNT(sc.成绩) 完成 FROM 选课情况 sc JOIN 开课情况 k USING(开课编号)"
                +" WHERE k.任课教师编号=? AND k.状态<>'停开'",user.id):db.need("SELECT COUNT(*) 总数,COUNT(成绩) 完成 FROM 选课情况");
        int total=r.n("总数"),done=r.n("完成"),pc=total==0?0:(int)Math.round(100.0*done/total);
        String target=admin?linkTo("REPORT_VIEW","AdmReport?report=classGrade","成绩统计"):
            student?linkTo("SELF","StuGrade","成绩查询"):linkTo("GRADE_INPUT","TeaIn","去录入");
        p.add("<section class='board-card'>");
        header(student?"累计课程通过率":"累计成绩录入",target);
        p.add("<div class='completion'><div class='donut'><svg viewBox='0 0 100 100' aria-hidden='true'>"
            +"<circle cx='50' cy='50' r='43'/><circle cx='50' cy='50' r='43' pathLength='100' stroke-dasharray='"+pc+" 100'/></svg>"
            +"<strong>"+(total==0?"—":pc+"%")+"</strong></div>"
            +"<dl><div><dt>"+(student?"已通过":"已录入")+"</dt><dd>"+done+"</dd></div><div><dt>"+(student?"未通过":"待录入")
            +"</dt><dd>"+(total-done)+"</dd></div></dl></div></section>");
    }
    private void dates(){
        p.add("<section class='board-card dates'>");
        header("学期日程",admin?linkTo("TERM_MANAGE","AdmTerm","学期设置"):badge(term.yes("开放")?"选课开放中":"选课未开放",term.yes("开放")));
        p.add("<dl>");
        for(String key:new String[]{"选课开始","选课截止","退课截止","录分截止"})
            p.add("<div><dt>"+e(key)+"</dt><dd>"+e(date(key))+"</dd></div>");
        p.add("</dl></section>");
    }
}

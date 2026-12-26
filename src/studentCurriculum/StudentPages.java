package studentCurriculum;

import java.sql.SQLException;
import java.util.*;
import studentCurriculum.Db.Row;
import static studentCurriculum.Page.*;

final class StudentPages {
    private final Page p;
    private final Db db;
    private final String id;
    StudentPages(Page page){p=page;db=p.db;id=p.actor.id;}
    void show() throws SQLException {
        switch(p.path){
        case "StuProfile":
            p.heading("个人信息","在此核对学籍信息和当前学习进度。");
            p.metrics(db.need("SELECT s.已修学分总数 已修学分,COALESCE(CAST(g.均绩 AS CHAR),'—') 平均学分绩点,"
                +"(SELECT COUNT(*) FROM 选课情况 sc WHERE sc.学号=s.学号 AND 成绩 IS NULL) 待录入,"
                +"(SELECT COUNT(*) FROM 补考重修记录 m WHERE m.学号=s.学号 AND m.有效 AND m.状态='待安排') 补考重修待办"
                +" FROM 学生 s LEFT JOIN 均绩 g USING(学号) WHERE s.学号=?",id));
            p.bar("学籍档案",link("StuReport","个人报表"));
            p.profile(db.need("SELECT 学号,姓名,性别,年龄,学院名称 学院,专业名称 专业,班级名称 班级,生源所在地,单位,"
                +"身份证号 FROM 学生扩展信息查询 WHERE 学号=?",id));
            break;
        case "StuCourse":
            p.heading("我的课程","仅可在本学期退课截止前退选尚未登记成绩的课程。");
            p.pageAction="<a class='button primary' href='StuChoose'>"+icon("plus")+"去选课</a>";
            p.table(p.paged("SELECT k.开课编号,k.开课学年 学年,k.学期名 学期,k.课程编号,k.课程名称,k.任课教师,k.上课时间,k.认定学分 学分,k.考核方式,k.学时,"
                +"(q.当前=1 AND NOW() BETWEEN q.选课开始 AND q.退课截止 AND sc.成绩 IS NULL AND k.状态='正常') 可退"
                +" FROM 选课情况 sc JOIN 教学班信息 k USING(开课编号) JOIN 学期 q ON q.学年=k.开课学年 AND q.学期=k.开课学期"
                +" WHERE sc.学号=? ORDER BY k.开课学年 DESC,k.开课学期 DESC,k.课程编号",id),
                "课程组合,学期组合,任课教师,上课时间,学分,考核方式,学时",
                r->r.yes("可退")?p.button(p.path,"退课",hidden("section",r.s("开课编号")),"确认退出《"+r.s("课程名称")+"》？"):badge("不可退",false));
            break;
        case "StuChoose": choose();break;
        case "StuGrade":
            p.heading("成绩查询","保留原始成绩。最终成绩按原成绩和历次有效补考、重修成绩的最高分计算。");
            String year=p.in.get("year");
            p.filters(options("year","学年",year,db.rows("SELECT DISTINCT 学年 id,学年 label FROM 学期 ORDER BY 学年 DESC"),"全部学年"));
            p.table(p.paged("SELECT v.开课学年 学年,k.学期名 学期,k.课程名称,k.任课教师,v.学分,v.原成绩,v.成绩 最终成绩,"
                +"CASE WHEN v.成绩 IS NULL THEN '待录入' WHEN v.成绩>=60 THEN '已通过' ELSE '未通过' END 状态 FROM 有效成绩 v JOIN 教学班信息 k USING(开课编号)"
                +" WHERE v.学号=? AND (?='' OR v.开课学年=?) ORDER BY v.开课学年 DESC,v.开课学期 DESC,v.课程编号",id,year,year),
                "学年,学期,课程名称,任课教师,学分,原成绩,最终成绩,状态");break;
        case "StuRewardPunishment":
            p.heading("奖惩记录","按登记日期查看个人奖励和处分。");
            p.table(p.paged("SELECT 类型,名称,级别,记录日期,说明,登记人 FROM 奖惩记录 WHERE 学号=? AND 有效=1 ORDER BY 记录日期 DESC,记录编号 DESC",id),
                "类型,名称,级别,记录日期,说明,登记人");break;
        case "StuMakeupRetake":
            p.heading("补考重修","查看历次成绩和处理状态。");
            p.table(p.paged("SELECT k.课程名称,k.任课教师,k.开课学年 学年,k.学期名 学期,m.类型,m.原成绩,m.登记成绩,v.成绩 最终成绩,m.状态,m.登记日期,m.备注"
                +" FROM 补考重修记录 m JOIN 有效成绩 v USING(开课编号,学号) JOIN 教学班信息 k USING(开课编号)"
                +" WHERE m.学号=? AND m.有效=1 ORDER BY m.登记日期 DESC,m.记录编号 DESC",id),
                "课程名称,任课教师,学年,学期,类型,原成绩,登记成绩,最终成绩,状态,登记日期,备注"); break;
        default:throw new Problem(404,"页面不存在。");
        }
    }
    private void choose() throws SQLException {
        Row term=p.current();
        String year=term.s("学年");int t=term.n("期");
        p.heading("选课","选课截止 "+term.s("选课截止")+"　退课截止 "+term.s("退课截止"));
        p.pageAction="<a class='button' href='StuCourse'>"+icon("calendar")+"我的课程</a>";
        Row stats=db.need("SELECT COUNT(*) 已选课程,COALESCE(SUM(k.认定学分),0) 已选学分,CAST(? AS DECIMAL(6,2)) 学分上限"
            +" FROM 选课情况 sc JOIN 开课情况 k USING(开课编号) WHERE sc.学号=? AND sc.开课学年=? AND sc.开课学期=?",term.s("学分上限"),id,year,t);
        p.metrics(stats);
        if(!term.yes("开放")){p.add(hint("当前不在选课时间内。开放时间为 "+term.s("选课开始")+" 至 "+term.s("选课截止")+"。"));return;}
        String filter=p.in.get("college",p.in.get("collegenum"));
        p.filters(options("college","开课学院",filter,db.rows("SELECT 学院编号 id,学院名称 label FROM 学院 WHERE 在用 ORDER BY 学院编号"),"全部学院")+p.search(),p.tabs("全部课程","可选","时间冲突"));
        String state=p.in.get("state");
        // The tabs and the action in each row must use the same eligibility decision.
        String eligibility="CASE WHEN 余量<=0 THEN '已满' WHEN 冲突课程<>'' THEN '时间冲突' WHEN 学分>? THEN '超学分' ELSE '可选' END";
        List<Row> list=p.paged("SELECT * FROM (SELECT pool.*,"+eligibility+" 选课状态 FROM (SELECT k.*,k.认定学分 学分,k.学院名称 开课学院,CONCAT(k.人数,' / ',k.容量) 已选人数,t.职称,d.学院名称 教师学院,"
            +"COALESCE((SELECT c.课程名称 FROM 选课情况 s JOIN 开课情况 other ON s.开课编号=other.开课编号 JOIN 课程 c ON c.课程编号=other.课程编号 WHERE s.学号=? AND s.开课学年=k.开课学年 AND s.开课学期=k.开课学期"
            +" AND other.周几=k.周几 AND other.起始节<=k.结束节 AND other.结束节>=k.起始节 ORDER BY other.起始节,other.开课编号 LIMIT 1),'') 冲突课程"
            +" FROM 教学班信息 k JOIN 教师 t ON k.任课教师编号=t.教师编号 JOIN 学院 d ON d.学院编号=t.学院编号 WHERE k.可用=1 AND k.开课学年=? AND k.开课学期=? AND (?='' OR k.学院编号=?)"
            +" AND CONCAT_WS(' ',k.课程名称,k.课程编号,k.任课教师) LIKE ? ESCAPE '!'"
            +" AND NOT EXISTS(SELECT 1 FROM 选课情况 s WHERE s.学号=? AND s.开课学年=k.开课学年 AND s.开课学期=k.开课学期 AND s.课程编号=k.课程编号)"
            +" AND NOT EXISTS(SELECT 1 FROM 有效成绩 v WHERE v.学号=? AND v.课程编号=k.课程编号 AND v.成绩>=60)"
            +") pool) result_list WHERE (?='' OR 选课状态=?) ORDER BY 课程编号,任课教师编号",
            stats.number("学分上限").subtract(stats.number("已选学分")),id,year,t,filter,filter,p.pattern(),id,id,state,state);
        p.table(list,"课程组合,教师组合,开课学院,学分学时,考核方式,上课时间,已选人数,余量",r->{
            String details=p.details("教师详情","教师详情","<dl class='facts'>"
                +"<div><dt>姓名</dt><dd>"+e(r.s("任课教师"))+"</dd></div><div><dt>职称</dt><dd>"+e(r.s("职称"))+"</dd></div>"
                +"<div><dt>所属学院</dt><dd>"+e(r.s("教师学院"))+"</dd></div><div><dt>教师编号</dt><dd>"+e(r.s("任课教师编号"))+"</dd></div></dl>");
            if(!"可选".equals(r.s("选课状态")))return details+badge(r.s("选课状态"),false);
            return details+p.button(p.path,"选课",hidden("section",r.s("开课编号")),"");
        });
        p.add(hint("同一学期每门课只能选一个教学班。已通过的课程不再显示，未排课的课程将在排课时再次核对冲突。"));
    }
}

package studentCurriculum;

import java.sql.SQLException;
import java.util.*;
import studentCurriculum.Db.Row;
import static studentCurriculum.Page.*;

final class TeacherPages {
    final Page p;
    final Db db;
    final String id;
    TeacherPages(Page page){p=page;db=p.db;id=p.actor.id;}
    static String scheduleFields(String cap,String day,String first,String last){
        StringBuilder b=new StringBuilder("<label>每周上课日<select name='day'>"+option("","未排课",day));
        for(int d=1;d<=7;d++)b.append(option(""+d,"周"+"一二三四五六日".charAt(d-1),day));
        return numeric("capacity","教学班容量",cap,1,2000)+b.append("</select></label>").toString()
            +field("first","起始节（选填）",first,"number","min='1' max='14'")+field("last","结束节（选填）",last,"number","min='1' max='14'")
            +hint("每周一个连续时段。暂未排课时，上课日及两项节次均留空。");
    }
    private String years() throws SQLException {
        return options("year","学年",p.in.get("year"),db.rows("SELECT DISTINCT 开课学年 id,开课学年 label FROM 开课情况 WHERE 任课教师编号=? ORDER BY 开课学年 DESC",id),"全部学年");
    }
    private String classes() throws SQLException {
        return options("class","班级",p.in.get("class"),db.rows("SELECT DISTINCT b.班级编号 id,b.班级名称 label FROM 班级 b JOIN 学生 s USING(班级编号)"
            +" JOIN 选课情况 sc USING(学号) JOIN 开课情况 k ON sc.开课编号=k.开课编号 WHERE k.任课教师编号=? ORDER BY id",id),"全部授课班级");
    }
    private List<Row> sections(String year) throws SQLException {
        return db.rows("SELECT 开课编号 id,CONCAT(开课学年,学期名,' · ',课程名称,' (',课程编号,')') label FROM 教学班信息"
            +" WHERE 任课教师编号=? AND 状态<>'停开' AND (?='' OR 开课学年=?) ORDER BY 开课学年 DESC,开课学期 DESC,课程编号",id,year,year);
    }
    void show() throws SQLException {
        String year=p.in.get("year"),cls=p.in.get("class"),key=p.in.get("section");
        String sort="asc".equals(p.in.get("sort"))?"ASC":"DESC";
        String order="<label>排序<select name='sort'>"+option("desc","从高到低",p.in.get("sort"))+option("asc","从低到高",p.in.get("sort"))+"</select></label>";
        switch(p.path){
        case "TeaProfile":
            p.heading("个人信息","查看本人的教学安排和成绩登记进度。");
            p.metrics(db.need("SELECT COUNT(DISTINCT k.开课编号) 教学班,COUNT(DISTINCT sc.学号) 选课学生,COUNT(sc.学号)-COUNT(sc.成绩) 待录入"
                +" FROM 开课情况 k LEFT JOIN 选课情况 sc USING(开课编号) WHERE 任课教师编号=? AND 状态<>'停开'",id));
            p.bar("教师档案",link("TeaCourse","任课课程")+link("TeaIn","成绩录入"));
            p.profile(db.need("SELECT 教师编号,姓名,性别,年龄,职称,电话,学院名称 所属学院 FROM 教师 JOIN 学院 USING(学院编号) WHERE 教师编号=?",id));break;
        case "TeaCourse":
            p.heading("任课课程","已选学生的教学班会保留，空班可在选课期内停开。");
            p.filters(years()+p.search());
            p.table(p.paged("SELECT k.*,k.开课学年 学年,k.学期名 学期,k.认定学分 学分,CONCAT(k.人数,' / ',k.容量) 人数容量,"
                +"(q.当前 AND NOW() BETWEEN q.选课开始 AND q.选课截止) 可停 FROM 教学班信息 k JOIN 学期 q ON q.学年=k.开课学年 AND q.学期=k.开课学期"
                +" WHERE k.任课教师编号=? AND (?='' OR k.开课学年=?) AND CONCAT(k.课程编号,k.课程名称) LIKE ? ESCAPE '!'"
                +" ORDER BY k.开课学年 DESC,k.开课学期 DESC,k.课程编号",id,year,year,p.pattern()),"课程组合,学期组合,上课时间,考核方式,学时,学分,人数容量,状态",
                r->"停开".equals(r.s("状态"))?"":r.n("人数")>0?link("TeaIn?section="+url(r.s("开课编号")),"成绩名单"):
                    r.yes("可停")?p.button(p.path,"取消开课",hidden("section",r.s("开课编号"))+hidden("version",r.s("版本")),"确认停开此教学班？"):"");
            break;
        case "TeaSetup":
            p.heading("开课管理",p.termLabel()+"　显示本学院本学期尚未开设的课程。");
            String cap=p.current().s("默认容量");
            p.table(p.paged("SELECT c.课程编号,c.课程名称,c.学时,c.学分,IF(c.考试或考查,'考查','考试') 考核方式,x.学院名称 FROM 课程 c"
                +" JOIN 学院 x USING(学院编号) JOIN 教师 t ON t.学院编号=c.学院编号 JOIN 学期 q ON q.学年=c.开课学年 AND q.学期=c.开课学期"
                +" WHERE c.在用 AND x.在用 AND t.教师编号=? AND q.当前 AND NOW()<=q.选课截止"
                +" AND NOT EXISTS(SELECT 1 FROM 开课情况 k WHERE k.课程编号=c.课程编号 AND k.任课教师编号=t.教师编号 AND k.状态<>'停开' AND k.开课学年=q.学年 AND k.开课学期=q.学期)"
                +" ORDER BY c.课程编号",id),"课程编号,课程名称,学院名称,学时,考核方式,学分",r->p.dialog("开课","开设 "+r.s("课程名称"),p.path,
                hidden("course",r.s("课程编号"))+scheduleFields(cap,"","","")));break;
        case "TeaIn": roster(key);break;
        case "TeaGpa":
            p.heading("班级均绩排名","仅显示本人所授学生，按班级分别排名。同分并列，未出分不排名。");
            p.filters(classes()+order);
            p.table(p.paged("SELECT IF(g.均绩 IS NULL,NULL,RANK() OVER(PARTITION BY b.班级编号 ORDER BY g.均绩 DESC)) 排名,"
                +"b.班级名称 班级,s.学号,s.姓名,s.已修学分总数 已修学分,g.均绩 FROM 学生 s JOIN 班级 b USING(班级编号) LEFT JOIN 均绩 g USING(学号)"
                +" WHERE (?='' OR s.班级编号=?) AND EXISTS(SELECT 1 FROM 选课情况 sc JOIN 开课情况 k USING(开课编号) WHERE sc.学号=s.学号 AND k.任课教师编号=?)"
                +" ORDER BY b.班级编号,g.均绩 IS NULL,g.均绩 "+sort+",s.学号",cls,cls,id),"排名,班级,学号,姓名,已修学分,均绩");break;
        case "TeaSingle":
            p.heading("单科成绩排名","按教学班和行政班分别排名，未录入不参与，同分并列。");
            p.filters(years()+options("section","教学班",key,sections(""),"所有教学班")+classes()+order);
            p.table(p.paged("SELECT IF(v.成绩 IS NULL,NULL,RANK() OVER(PARTITION BY v.开课编号,b.班级编号 ORDER BY v.成绩 DESC)) 排名,"
                +"s.学号,s.姓名,b.班级名称 班级,k.课程名称,k.开课学年 学年,k.学期名 学期,v.成绩 最终成绩,IF(v.成绩 IS NULL,'待录入','已录入') 状态"
                +" FROM 有效成绩 v JOIN 学生 s USING(学号) JOIN 班级 b USING(班级编号) JOIN 教学班信息 k USING(开课编号)"
                +" WHERE k.任课教师编号=? AND (?='' OR k.开课学年=?) AND (?='' OR k.开课编号=?) AND (?='' OR b.班级编号=?)"
                +" ORDER BY k.开课学年 DESC,k.开课编号,b.班级编号,v.成绩 IS NULL,v.成绩 "+sort+",s.学号",id,year,year,key,key,cls,cls),
                "排名,学号,姓名,班级,课程名称,学年,学期,最终成绩,状态");break;
        case "TeaAve":
            p.heading("课程平均分","按本人授课的实际选课学生统计。未出成绩的记录不计入平均分。");
            p.filters(years()+options("section","教学班",key,sections(""),"所有教学班")+classes());
            p.table(p.paged("SELECT k.开课学年 学年,k.学期名 学期,b.班级名称 班级,k.课程编号,k.课程名称,COUNT(*) 选课人数,COUNT(v.成绩) 已录入,ROUND(AVG(v.成绩),2) 平均成绩"
                +" FROM 有效成绩 v JOIN 教学班信息 k USING(开课编号) JOIN 学生 s USING(学号) JOIN 班级 b USING(班级编号)"
                +" WHERE k.任课教师编号=? AND (?='' OR k.开课学年=?) AND (?='' OR k.开课编号=?) AND (?='' OR b.班级编号=?)"
                +" GROUP BY k.开课编号,k.开课学年,k.学期名,b.班级编号,b.班级名称,k.课程编号,k.课程名称 ORDER BY 学年 DESC,k.开课编号,b.班级编号",
                id,year,year,key,key,cls,cls),"学年,学期,班级,课程编号,课程名称,选课人数,已录入,平均成绩");break;
        default: throw new Problem(404,"页面不存在。");
        }
    }
    private void roster(String key) throws SQLException {
        p.heading("成绩录入","按实际选课名单登记，允许分批填写。保存时整批校验，失败不会覆盖已保存的成绩。");
        p.filters(options("section","教学班",key,sections(""),"请选择教学班"));
        if(key.isEmpty()){p.add(empty("请选择教学班并点击查询，查看学生名单和成绩。"));return;}
        Row k=db.need("SELECT k.课程名称,k.开课学年,k.学期名,q.录分截止,(NOW() BETWEEN q.选课开始 AND q.录分截止 AND k.状态='正常') 可录"
            +" FROM 教学班信息 k JOIN 学期 q ON k.开课学年=q.学年 AND k.开课学期=q.学期 WHERE k.开课编号=? AND k.任课教师编号=?",key,id);
        List<Row> rows=db.rows("SELECT s.学号,s.姓名,b.班级名称 班级,v.原成绩,v.成绩 最终成绩,v.版本,"
            +"EXISTS(SELECT 1 FROM 补考重修记录 m WHERE m.学号=s.学号 AND m.开课编号=v.开课编号 AND m.有效) 有补考"
            +" FROM 有效成绩 v JOIN 学生 s USING(学号) LEFT JOIN 班级 b USING(班级编号) WHERE v.开课编号=? AND v.教师编号=? ORDER BY s.学号",key,id);
        p.bar(k.s("课程名称")+" · "+rows.size()+" 人",badge(k.yes("可录")?"可录入":"只读",k.yes("可录")));
        p.add(hint("录分截止 "+k.s("录分截止")+"。分数为 0 至 100，最多 3 位小数。已有补考的原成绩已锁定。"));
        if(!k.yes("可录")||rows.isEmpty()){p.table(rows,"学号,姓名,班级,原成绩,最终成绩");return;}
        p.add(p.begin(p.path)+hidden("section",key)+hidden("rowCount",rows.size()));
        p.table(rows,"学号,姓名,班级,原成绩,最终成绩",r->hidden("ver_"+r.s("学号"),r.s("版本"))
            +field("mark_"+r.s("学号"),"分数",r.s("原成绩"),"number","min='0' max='100' step='0.001' aria-label='"+e(r.s("姓名"))+"的分数' "+(r.yes("有补考")?"readonly":"")));
        p.add("<div class='savebar'><span data-progress role='status'></span><button type='button' data-next-mark hidden>下一处空分数</button>"+submit("保存成绩")+"</div></form>");
    }
}

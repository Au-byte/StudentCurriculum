package studentCurriculum;

import java.util.*;
import java.sql.SQLException;
import static studentCurriculum.Page.*;
import studentCurriculum.Db.Row;

/** Reports are whitelisted; the browser selects report keys, never SQL or identifiers. */
final class Reports {
    private final Map<String,Report> menu=new LinkedHashMap<>();
    private final Page p;
    private static final class Report {
        final String label,cols,sql;
        Report(String label,String cols,String sql){this.label=label;this.cols=cols;this.sql=sql;}
    }
    private void add(String key,String title,String columns,String sql){menu.put(key,new Report(title,columns,sql));}
    Reports(Page page){
        p=page;
        switch(p.actor.role){
            case "ADMIN":admin();break;
            case "TEACHER":teacher();break;
            case "STUDENT":student();break;
            default:throw new Problem(403,"无法查看报表。");
        }
    }
    private static final String ROSTER=" FROM 有效成绩 v JOIN 学生 s USING(学号) JOIN 教学班信息 k USING(开课编号) LEFT JOIN 班级 b USING(班级编号)";
    private static final String MARKS="SELECT k.开课学年 学年,k.学期名 学期,k.课程编号,k.课程名称,k.任课教师,v.学号,s.姓名,b.班级名称,v.原成绩,v.成绩 最终成绩"+ROSTER;
    private static final String RESIT="SELECT m.学号,s.姓名,k.课程名称,k.任课教师,k.开课学年 学年,k.学期名 学期,m.类型,m.原成绩,m.登记成绩,m.状态,m.登记日期,m.备注"
        +" FROM 补考重修记录 m JOIN 学生 s USING(学号) JOIN 教学班信息 k USING(开课编号) WHERE m.有效=1";
    private static final String REWARD="SELECT r.学号,s.姓名,类型,名称,级别,记录日期,说明,登记人 FROM 奖惩记录 r JOIN 学生 s USING(学号) WHERE r.有效=1";
    private static final String STUDENT="SELECT v.学号,v.姓名,v.性别,v.年龄,v.学院名称,v.专业名称,v.班级名称,"
        +"v.身份证号,v.已修学分总数 已修学分,g.均绩"
        +" FROM 学生扩展信息查询 v LEFT JOIN 均绩 g USING(学号)";
    private static final String TEACHER="SELECT t.教师编号,t.姓名,t.性别,t.年龄,t.职称,t.电话,x.学院名称 FROM 教师 t JOIN 学院 x USING(学院编号)";
    private void admin(){
        add("overview","系统总览","指标,数值","SELECT '在读学生' 指标,COUNT(*) 数值 FROM 学生 WHERE 在用 UNION ALL SELECT '在用教师',COUNT(*) FROM 教师 WHERE 在用"
            +" UNION ALL SELECT '在用课程',COUNT(*) FROM 课程 WHERE 在用 UNION ALL SELECT '教学班（含归档）',COUNT(*) FROM 开课情况 WHERE 状态<>'停开'"
            +" UNION ALL SELECT '学院',COUNT(*) FROM 学院 WHERE 在用 UNION ALL SELECT '专业',COUNT(*) FROM 专业 WHERE 在用"
            +" UNION ALL SELECT '选课人次',COUNT(*) FROM 选课情况 UNION ALL SELECT '已录入成绩',COUNT(成绩) FROM 选课情况"
            +" UNION ALL SELECT '有效奖惩',COUNT(*) FROM 奖惩记录 WHERE 有效 UNION ALL SELECT '有效补考重修',COUNT(*) FROM 补考重修记录 WHERE 有效");
        add("students","学生名单","学号,姓名,性别,年龄,学院名称,专业名称,班级名称,身份证号,已修学分,均绩,状态",STUDENT.replace("g.均绩 FROM","g.均绩,IF(st.在用,'在用','已停用') 状态 FROM")+" JOIN 学生 st USING(学号) ORDER BY v.学号");
        add("teachers","教师名单","教师编号,姓名,性别,年龄,职称,电话,学院名称,状态",TEACHER.replace("x.学院名称 FROM","x.学院名称,IF(t.在用,'在用','已停用') 状态 FROM")+" ORDER BY 教师编号");
        add("courses","课程名单","课程编号,课程名称,学时,考核方式,学分,状态","SELECT 课程编号,课程名称,学时,IF(考试或考查,'考查','考试') 考核方式,学分,IF(在用,'在用','已停用') 状态 FROM 课程 ORDER BY 课程编号");
        add("classes","班级名单","班级编号,班级名称,学院名称,专业名称,学生人数","SELECT b.班级编号,b.班级名称,x.学院名称,m.专业名称,COUNT(s.学号) 学生人数 FROM 班级 b JOIN 专业 m USING(专业编号) JOIN 学院 x USING(学院编号) LEFT JOIN 学生 s ON b.班级编号=s.班级编号 AND s.在用 GROUP BY b.班级编号,b.班级名称,x.学院名称,m.专业名称 ORDER BY b.班级编号");
        add("colleges","学院名单","学院编号,学院名称,联系电话,办公地点","SELECT 学院编号,学院名称,联系电话,办公地点 FROM 学院 WHERE 在用 ORDER BY 学院编号");
        add("majors","专业名单","专业编号,专业名称,专业方向,学院名称,学生人数","SELECT m.专业编号,m.专业名称,m.专业方向,x.学院名称,COUNT(s.学号) 学生人数 FROM 专业 m JOIN 学院 x USING(学院编号) LEFT JOIN 学生 s ON s.专业编号=m.专业编号 AND s.在用 WHERE m.在用 GROUP BY m.专业编号,m.专业名称,m.专业方向,x.学院名称 ORDER BY m.专业编号");
        add("departments","学院专业统计","学院名称,专业名称,学生人数","SELECT v.学院名称,v.专业名称,COUNT(*) 学生人数 FROM 学生扩展信息查询 v JOIN 学生 s USING(学号) WHERE s.在用 GROUP BY v.学院名称,v.专业名称 ORDER BY v.学院名称,v.专业名称");
        add("classGrade","班级成绩统计","班级名称,学年,学期,课程名称,选课人数,平均成绩,及格人数,不及格人数,待录入","SELECT 班级名称,开课学年 学年,IF(开课学期,'上学期','下学期') 学期,课程名称,选课人数,平均成绩,及格人数,不及格人数,待录入 FROM 班级成绩统计 ORDER BY 开课学年 DESC,开课学期 DESC,班级编号,课程编号");
        add("opened","开课统计","学年,学期,课程名称,任课教师,人数,容量,上课时间,状态","SELECT 开课学年 学年,学期名 学期,课程名称,任课教师,人数,容量,上课时间,状态 FROM 教学班信息 ORDER BY 开课学年 DESC,开课编号");
        add("detail","选课成绩明细","学年,学期,课程编号,课程名称,任课教师,学号,姓名,班级名称,原成绩,最终成绩",MARKS+" ORDER BY k.开课学年 DESC,k.开课编号,v.学号");
        add("rewards","奖惩统计","学号,姓名,奖励次数,处分次数","SELECT * FROM 学生奖惩统计 WHERE 奖励次数+处分次数>0 ORDER BY 学号");
        add("reward","奖惩明细","学号,姓名,类型,名称,级别,记录日期,说明,登记人",REWARD+" ORDER BY r.记录日期 DESC,r.记录编号 DESC");
        add("resitStats","补考重修统计","类型,状态,人次,原成绩均值,登记成绩均值","SELECT 类型,状态,COUNT(*) 人次,ROUND(AVG(原成绩),2) 原成绩均值,ROUND(AVG(登记成绩),2) 登记成绩均值 FROM 补考重修记录 WHERE 有效 GROUP BY 类型,状态 ORDER BY 类型,状态");
        add("resit","补考重修明细","学号,姓名,课程名称,任课教师,学年,学期,类型,原成绩,登记成绩,状态,登记日期,备注",RESIT+" ORDER BY m.登记日期 DESC,m.记录编号 DESC");
    }
    private void teacher(){
        add("profile","个人资料","教师编号,姓名,性别,年龄,职称,电话,学院名称",TEACHER+" WHERE t.教师编号=?");
        add("course","任课课程","学年,学期,课程编号,课程名称,学时,认定学分,考核方式,人数,上课时间","SELECT 开课学年 学年,学期名 学期,课程编号,课程名称,学时,认定学分,考核方式,人数,上课时间 FROM 教学班信息 WHERE 任课教师编号=? AND 状态<>'停开' ORDER BY 开课学年 DESC,开课编号");
        add("summary","成绩汇总","学年,学期,课程编号,课程名称,选课人数,已登记,平均成绩,及格人数,不及格人数",
            "SELECT k.开课学年 学年,k.学期名 学期,k.课程编号,k.课程名称,COUNT(v.学号) 选课人数,COUNT(v.成绩) 已登记,ROUND(AVG(v.成绩),2) 平均成绩,COUNT(IF(v.成绩>=60,1,NULL)) 及格人数,COUNT(IF(v.成绩<60,1,NULL)) 不及格人数"
            +" FROM 教学班信息 k LEFT JOIN 有效成绩 v USING(开课编号) WHERE k.任课教师编号=? AND k.状态<>'停开' GROUP BY k.开课编号,k.开课学年,k.学期名,k.课程编号,k.课程名称 ORDER BY k.开课学年 DESC,k.开课编号");
        add("detail","学生成绩明细","学年,学期,课程名称,学号,姓名,班级名称,原成绩,最终成绩",MARKS+" WHERE k.任课教师编号=? ORDER BY k.开课学年 DESC,k.开课编号,v.学号");
    }
    private void student(){
        add("profile","个人资料","学号,姓名,性别,年龄,学院名称,专业名称,班级名称,身份证号,已修学分,均绩",STUDENT+" WHERE v.学号=?");
        add("course","我的课程","学年,学期,课程编号,课程名称,任课教师,学时,考核方式,认定学分,上课时间","SELECT k.开课学年 学年,k.学期名 学期,k.课程编号,k.课程名称,k.任课教师,k.学时,k.考核方式,k.认定学分,k.上课时间 FROM 选课情况 s JOIN 教学班信息 k USING(开课编号) WHERE s.学号=? ORDER BY 学年 DESC,k.开课编号");
        add("grade","成绩单","学年,学期,课程编号,课程名称,任课教师,原成绩,最终成绩",MARKS+" WHERE v.学号=? ORDER BY k.开课学年 DESC,k.开课编号");
        add("reward","奖惩记录","类型,名称,级别,记录日期,说明,登记人",REWARD+" AND r.学号=? ORDER BY 记录日期 DESC,记录编号 DESC");
        add("resit","补考重修","课程名称,任课教师,学年,学期,类型,原成绩,登记成绩,状态,登记日期,备注",RESIT+" AND m.学号=? ORDER BY 登记日期 DESC,记录编号 DESC");
    }
    void show() throws SQLException{
        p.heading("统计报表","点击名称查看单项报表，勾选多项可合并预览和打印全部记录。");
        String key=p.in.get("report",menu.keySet().iterator().next());
        boolean printing="1".equals(p.in.get("preview"));
        List<String> selected=printing?Arrays.asList(p.in.all("pick")):Collections.singletonList(key);
        Problem.require(!selected.isEmpty() && menu.keySet().containsAll(selected),"请选择有效报表。");
        p.add("<form class='report-options' method='get' action='"+p.path+"'><div class='picks'>");
        for(Map.Entry<String,Report> item:menu.entrySet()){
            String name=item.getKey();
            p.add("<div><input type='checkbox' aria-label='选择"+e(item.getValue().label)+"' value='"+name+"' name='pick' "+(selected.contains(name)?"checked":"")+">"
                +"<a "+(selected.contains(name)?"class='chosen'":"")+" href='"+p.path+"?report="+name+"'>"+e(item.getValue().label)+"</a></div>");
        }
        p.add("</div><div class='actions'><button class='text-only' type='button' data-pick-all hidden>全选</button>"
            +"<span class='count' data-picked role='status'></span>"+hidden("preview","1")+submit("预览所选报表")+(printing?"<button type='button' data-print>打印全部所选</button>":"")+"</div></form>");
        for(String name:new LinkedHashSet<>(selected)){
            Report r=menu.get(name);
            Object[] args=p.actor.role.equals("ADMIN")?new Object[0]:new Object[]{p.actor.id};
            List<Row> rows=printing?p.db.rows(r.sql,args):p.paged(r.sql,args);
            p.add("<section class='report'>");
            p.bar(r.label,printing?"":link(p.path+"?preview=1&pick="+name,"打印预览"));
            p.table(rows,r.cols);p.add("</section>");
        }
    }
}

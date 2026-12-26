package studentCurriculum;

import java.math.BigDecimal;
import java.sql.SQLException;
import java.util.*;
import static studentCurriculum.Problem.*;
import studentCurriculum.Db.Row;

final class GradeService {
    final Account user;
    final Db db;
    GradeService(Db db,Account user){this.db=db;this.user=user;}

    /** Validate the entire submitted roster before updating any row, including versions. */
    String save(Input in) throws SQLException {
        String key=in.code("section",15);
        Row term=EnrollmentService.sectionTerm(db,key,false);
        Row offered=db.need("SELECT 任课教师编号,状态 FROM 开课情况 WHERE 开课编号=? FOR UPDATE",key);
        allow(user.id.equals(offered.s("任课教师编号")));
        require(term.yes("可录") && offered.s("状态").equals("正常"),"已超过录分期限或教学班已归档。");
        List<Row> rows=db.rows("SELECT 学号,成绩,版本 FROM 选课情况 WHERE 开课编号=? ORDER BY 学号 FOR UPDATE",key);
        require(!rows.isEmpty() && rows.size()==in.integer("rowCount",1,2000),"名单已变化，请刷新后重试。");
        Map<String,BigDecimal> edits=new TreeMap<>();
        for(Row r:rows){
            String id=r.s("学号");
            require(in.request.getParameter("mark_"+id)!=null,"成绩单不完整，请刷新后重试。");
            if(in.integer("ver_"+id,0,Integer.MAX_VALUE)!=r.n("版本")) throw new Problem(409,"成绩已被更新，本次未保存，请刷新核对。");
            if(in.get("mark_"+id).isEmpty()){
                require(r.s("成绩").isEmpty(),"请保留已录入的分数。未录入的成绩可以留空。");
                continue;
            }
            BigDecimal grade=in.grade("mark_"+id);
            if(r.s("成绩").isEmpty() || grade.compareTo(r.number("成绩"))!=0){
                require(!db.exists("SELECT 1 FROM 补考重修记录 WHERE 学号=? AND 开课编号=? AND 有效=1",id,key),
                    "该成绩已有补考或重修记录，请先由管理员核对。");
                edits.put(id,grade);
            }
        }
        for(String id:edits.keySet()) db.need("SELECT 学号 FROM 学生 WHERE 学号=? FOR UPDATE",id);
        for(Row row:rows){
            String id=row.s("学号");
            if(!edits.containsKey(id))continue;
            BigDecimal mark=edits.get(id);
            changed(db.update("UPDATE 选课情况 SET 成绩=?,版本=版本+1 WHERE 开课编号=? AND 学号=? AND 版本=?",mark,key,id,row.n("版本")));
            db.credits(id);
            db.audit(user,"录入成绩",key+"/"+id,(row.s("成绩").isEmpty()?"待录入":row.s("成绩"))+" → "+mark.toPlainString());
        }
        return edits.isEmpty()?"分数没有变化。":"已保存 "+edits.size()+" 条成绩，学分已同步。";
    }
    String resit(Input in,String action) throws SQLException {
        boolean create=action.equals("create"),voided=action.equals("void");
        int id=create?0:in.integer("id",1,Integer.MAX_VALUE);
        Row ref=create?null:db.need("SELECT 学号,开课编号 FROM 补考重修记录 WHERE 记录编号=? AND 有效=1",id);
        String[] pair=create?in.text("pair",28).split("[|]",-1):new String[]{ref.s("学号"),ref.s("开课编号")};
        require(pair.length==2 && pair[0].length()==12 && pair[1].length()<=15,"请选择有效的学生选课记录。");
        String student=pair[0],key=pair[1];
        db.need("SELECT 开课编号 FROM 开课情况 WHERE 开课编号=? FOR UPDATE",key);
        Row sc=db.need("SELECT 成绩 FROM 选课情况 WHERE 学号=? AND 开课编号=? FOR UPDATE",student,key);
        db.need("SELECT 学号 FROM 学生 WHERE 学号=? FOR UPDATE",student);
        String target=key+"/"+student;
        if(voided){
            String reason=in.text("reason",120);
            changed(db.update("UPDATE 补考重修记录 SET 有效=0,版本=版本+1 WHERE 记录编号=? AND 有效=1 AND 版本=?",id,in.version()));
            db.audit(user,"作废补考重修",target,"记录 "+id+" · "+reason);
        }else{
            require(!sc.s("成绩").isEmpty() && sc.number("成绩").compareTo(BigDecimal.valueOf(60))<0,"请选择已有不及格成绩的选课记录。");
            BigDecimal grade=in.get("grade").isEmpty()?null:in.grade("grade");
            String state=grade==null?"待安排":grade.compareTo(BigDecimal.valueOf(60))>=0?"已通过":"未通过";
            String note=in.optional("note",255);
            if(create){
                require(!db.exists("SELECT 1 FROM 补考重修记录 WHERE 学号=? AND 开课编号=? AND 有效=1 AND 状态 IN ('待安排','已通过')",student,key),
                    "该课程已有待办或已通过记录。");
                changed(db.update("INSERT INTO 补考重修记录(学号,开课编号,类型,原成绩,登记成绩,状态,登记日期,备注) VALUES(?,?,?,?,?,?,?,?)",
                    student,key,in.choice("type","补考","重修"),sc.number("成绩"),grade,state,in.date("date"),note));
            } else {
                Row old=db.need("SELECT 登记成绩 FROM 补考重修记录 WHERE 记录编号=? AND 有效=1 FOR UPDATE",id);
                require(old.s("登记成绩").isEmpty() || grade!=null,"已经登记的分数不能清空，可更正或作废。");
                changed(db.update("UPDATE 补考重修记录 SET 登记成绩=?,状态=?,备注=?,版本=版本+1 WHERE 记录编号=? AND 版本=? AND 有效=1",
                    grade,state,note,id,in.version()));
                db.audit(user,"更正补考重修",target,"记录 "+id+" · "+old.s("登记成绩")+" → "+(grade==null?"待安排":grade.toPlainString()));
            }
            if(create) db.audit(user,"登记补考重修",target,state);
        }
        db.credits(student);
        return "记录已保存，最终成绩、学分和均绩已同步。";
    }
}

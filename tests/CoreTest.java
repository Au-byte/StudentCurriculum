package studentCurriculum;

import java.util.concurrent.*;
import java.util.*;
import java.lang.reflect.Proxy;
import javax.servlet.http.HttpServletRequest;
import com.mysql.cj.jdbc.MysqlDataSource;

/** Integration tests on a disposable, isolated copy of the bundled demo. Never use live data. */
public final class CoreTest {
    static MysqlDataSource ds;
    static final String key="J0006T000120250", a="202406060101", b="202406060102";
    static void check(boolean value,String label) {
        if(!value) throw new AssertionError(label);
        System.out.println("OK "+label);
    }
    static Account actor(Db db,String role,String id) throws Exception {
        return Account.load(db,role,id,null,1,true);
    }
    static int race(String id,CyclicBarrier both) throws Exception {
        try {
            return Db.transaction(ds,d->{
                Account u=actor(d,"STUDENT",id);
                both.await(10,TimeUnit.SECONDS);
                new EnrollmentService(d,u).choose(key);
                return 1;
            });
        } catch(Problem e) { if(!e.getMessage().contains("已满")) throw e; return 0; }
    }
    static Input form(Map<String,String> data){
        return new Input((HttpServletRequest)Proxy.newProxyInstance(CoreTest.class.getClassLoader(),
            new Class<?>[]{HttpServletRequest.class},(obj,method,args)->data.get((String)args[0])));
    }
    static void expect(Db.Work<?> work,String message) throws Exception{
        try { Db.transaction(ds,work); throw new AssertionError("Expected rejection: "+message); }
        catch(Problem e){check(e.getMessage().contains(message),message);}
    }
    static void expectConstraint(Db.Work<?> work,int expected,String message) throws Exception {
        try {
            Db.transaction(ds,d->{ work.run(d); throw new AssertionError("Expected database constraint: "+message); });
        } catch(java.sql.SQLException e) {
            if(e.getErrorCode()!=expected) throw e;
            check(true,message);
        }
    }
    public static void main(String[] argv) throws Exception{
        if(argv.length!=1 || !argv[0].matches("scs_qa_[0-9_]+")) throw new IllegalArgumentException("Requires disposable scs_qa_... DB");
        ds=new MysqlDataSource();
        int port = Integer.parseInt(System.getenv("SCS_QA_PORT"));
        if (port < 1024 || port > 65535) throw new IllegalArgumentException("Expected isolated MySQL port");
        ds.setUrl("jdbc:mysql://127.0.0.1:"+port+"/"+argv[0]+"?characterEncoding=UTF-8&serverTimezone=Asia/Shanghai");
        ds.setUser(System.getenv("SCS_QA_USER")); ds.setPassword(System.getenv("MYSQL_PWD"));
        Db.transaction(ds,d->{
            check(d.count("SELECT COUNT(*) FROM 选课情况")==108,"baseline");
            d.update("UPDATE 开课情况 SET 容量=1 WHERE 开课编号=?",key);
            return true;
        });
        CyclicBarrier barrier=new CyclicBarrier(2);
        ExecutorService ex=Executors.newFixedThreadPool(2);
        try {
            Future<Integer> f1=ex.submit(()->race(a,barrier)), f2=ex.submit(()->race(b,barrier));
            check(f1.get(30,TimeUnit.SECONDS)+f2.get(30,TimeUnit.SECONDS)==1,"last seat atomic");
        }finally{ex.shutdownNow();}
        String winner=Db.transaction(ds,d->{
            check(d.count("SELECT COUNT(*) FROM 选课情况 WHERE 开课编号=?",key)==1,"one seat persisted");
            return d.need("SELECT 学号 FROM 选课情况 WHERE 开课编号=?",key).s("学号");
        });
        expect(d->new EnrollmentService(d,actor(d,"STUDENT",winner)).choose("J0006T000820250"),"重复");
        expect(d->new EnrollmentService(d,actor(d,"TEACHER","T0001")).cancel(key,0),"已有学生");
        Db.transaction(ds,d->{
            new EnrollmentService(d,actor(d,"STUDENT",winner)).drop(key);
            d.update("UPDATE 开课情况 SET 容量=50 WHERE 开课编号=?",key);
            return true;
        });
        expect(d->{
            d.update("UPDATE 学期 SET 学分上限=2.5 WHERE 当前=1");
            return new EnrollmentService(d,actor(d,"STUDENT",a)).choose(key);
        },"学分上限");
        expect(d->{
            d.update("UPDATE 学期 SET 选课开始=NOW()+INTERVAL 1 DAY WHERE 当前=1");
            return new EnrollmentService(d,actor(d,"STUDENT",a)).choose(key);
        },"选课时段");
        expect(d->{
            d.update("INSERT INTO 开课情况(开课编号,课程编号,任课教师编号,开课学年,开课学期,认定学分) VALUES('QA_PASSED','J0001','T0001','2025',0,4)");
            return new EnrollmentService(d,actor(d,"STUDENT",a)).choose("QA_PASSED");
        },"已通过");
        expect(d->{
            d.update("UPDATE 开课情况 SET 周几=1,起始节=1,结束节=2 WHERE 开课编号 IN (?,?)",key,"J0007T000120250");
            EnrollmentService svc=new EnrollmentService(d,actor(d,"STUDENT",a));
            svc.choose(key);
            return svc.choose("J0007T000120250");
        },"时间冲突");
        expectConstraint(d->d.update("INSERT INTO 选课情况(学号,开课编号,课程编号,开课学年,开课学期) VALUES(?, 'J0001T000520240','J0001','2024',0)",a),1062,"database prevents duplicate enrollment");
        expectConstraint(d->d.update("UPDATE 选课情况 SET 成绩=100.001 WHERE 学号=? AND 开课编号='J0001T000120240'",a),3819,"database grade range");
        expectConstraint(d->d.update("UPDATE 学生 SET 班级编号='2001' WHERE 学号=?",a),1452,"database class/major consistency");
        Db.transaction(ds,d->{
            check(d.count("SELECT COUNT(*) FROM 选课情况")==108,"failed operations leave enrollments unchanged");
            Account stu=actor(d,"STUDENT",a),teacher=actor(d,"TEACHER","T0007"),admin=actor(d,"ADMIN","A001");
            check(stu.has("COURSE_SELECT")&&!stu.has("GRADE_INPUT")&&teacher.has("GRADE_INPUT")&&!teacher.has("STUDENT_MANAGE")&&admin.has("TERM_MANAGE"),"role grants");
            return true;
        });
        Map<String,String> m=new HashMap<>();
        m.put("section","M0002T000720241");m.put("rowCount","24");
        Db.transaction(ds,d->{
            d.update("UPDATE 学期 SET 录分截止=NOW()+INTERVAL 1 DAY WHERE 学年='2024' AND 学期=1");
            for(Db.Row r:d.rows("SELECT 学号,成绩 FROM 选课情况 WHERE 开课编号=?",m.get("section"))){
                m.put("mark_"+r.s("学号"),"88.5");m.put("ver_"+r.s("学号"),"0");
            }
            return true;
        });
        m.put("ver_202406070112","1");
        expect(d->new GradeService(d,actor(d,"TEACHER","T0007")).save(form(m)),"成绩已被更新");
        m.put("ver_202406070112","0");
        m.put("mark_202406070112","105");
        expect(d->new GradeService(d,actor(d,"TEACHER","T0007")).save(form(m)),"范围");
        m.put("mark_202406070112","100.0");
        try {
            Db.transaction(ds,d->{
                new GradeService(d,actor(d,"TEACHER","T0007")).save(form(m));
                check(d.count("SELECT COUNT(*) FROM 选课情况 WHERE 开课编号=? AND 版本=1",m.get("section"))==24,"cross-department roster + decimal 100");
                throw new Problem("模拟最终步骤失败");
            });
        }catch(Problem p){check(p.getMessage().contains("模拟最终步骤失败"),"injected failure after writes");}
        Db.transaction(ds,d->{
            check(d.count("SELECT COUNT(*) FROM 选课情况 WHERE 版本<>0")==0,"grade rollback");
            check(d.count("SELECT COUNT(*) FROM 学生 JOIN 学分汇总 USING(学号) WHERE 已修学分总数<>学分")==0,"credit consistency");
            check(d.count("SELECT COUNT(*) FROM 操作日志 WHERE 操作='录入成绩'")==0,"audit rollback");
            d.update("UPDATE 学期 SET 录分截止=CURDATE()-INTERVAL 1 DAY WHERE 学年='2024' AND 学期=1");
            return true;
        });
    }
}

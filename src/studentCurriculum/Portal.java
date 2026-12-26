package studentCurriculum;

import java.io.IOException;
import java.sql.SQLException;
import java.util.*;
import java.util.logging.Level;
import java.util.logging.Logger;
import javax.naming.InitialContext;
import javax.servlet.*;
import javax.servlet.http.*;
import javax.sql.DataSource;
import static studentCurriculum.Problem.*;
import static studentCurriculum.Page.*;

/** All application requests pass through one deny-by-default gate. */
public final class Portal implements Filter {
    private static final Logger LOG=Logger.getLogger(Portal.class.getName());
    private DataSource pool;
    private final Map<String,String> access=new HashMap<>();
    private final Map<String,String> targets=new HashMap<>();
    private void register(String permission,String page,String... writes){
        access.put(page,permission);
        for(String write:writes){access.put(write,permission);targets.put(write,page);}
    }
    public void init(FilterConfig config) throws ServletException {
        try{pool=(DataSource)new InitialContext().lookup("java:comp/env/jdbc/SCS");}
        catch(Exception ex){throw new ServletException("Database resource jdbc/SCS unavailable",ex);}
        register("TEACHER_MANAGE","AdmTeacher","AdmTAdd","AdmTChange","AdmTDelete");
        register("STUDENT_MANAGE","AdmStudent","AdmSAdd","StuSChange","AdmSDelete");
        register("COURSE_MANAGE","AdmCourse","AdmCAdd","AdmCChange","AdmCDelete");
        register("ORG_MANAGE","AdmCollegeMajor","AdmCollegeAdd","AdmCollegeChange","AdmCollegeDelete","AdmMajorAdd","AdmMajorChange","AdmMajorDelete","AdmClassAdd");
        register("REWARD_MANAGE","AdmRewardPunishment","AdmRewardPunishmentAdd","AdmRewardPunishmentChange","AdmRewardPunishmentDelete");
        register("MAKEUP_RETAKE","AdmMakeupRetake","AdmMakeupRetakeAdd","AdmMakeupRetakeChange","AdmMakeupRetakeDelete");
        register("ACCOUNT_MANAGE","AdmAdmin","AdmAdminAdd");
        register("TERM_MANAGE","AdmTerm");register("TERM_MANAGE","AdmSection");register("AUDIT_VIEW","AdmAudit");
        for(String path:new String[]{"Workspace","TeaProfile","StuProfile","SystemIntro","StuGrade","StuRewardPunishment","StuMakeupRetake",
            "StuCPassword","AdmCPassword","TeaCPassword"})register("SELF",path);
        for(String path:new String[]{"TeaCourse","TeaSetup","TeaGpa","TeaSingle","TeaAve"})register("TEACH",path);
        register("GRADE_INPUT","TeaIn");
        register("COURSE_SELECT","StuCourse");register("COURSE_SELECT","StuChoose");
        for(String path:new String[]{"TeaReport","AdmReport","StuReport"})register("REPORT_VIEW",path);
    }
    public void destroy(){}
    private static final class Result {
        String next,notice;
        Account login;
        Page page;
        Result(String path,String text){next=path;notice=text;}
        Result(Account user,String text){this(user.home(),text);login=user;}
        Result(Page content){page=content;}
    }
    private String token(HttpSession s){
        synchronized(s){
            if(s.getAttribute("csrf")==null)s.setAttribute("csrf",Passwords.token());
            return (String)s.getAttribute("csrf");
        }
    }
    private void checkRoute(Account a,String path){
        String page=targets.getOrDefault(path,path);
        String role=page.startsWith("Adm")?"ADMIN":page.startsWith("Stu")?"STUDENT":page.startsWith("Tea")?"TEACHER":"";
        allow((role.isEmpty()||role.equals(a.role)) && a.has(access.get(path)));
    }
    private Result transact(Db db,HttpSession session,Input in,String path,boolean post,String csrf) throws Exception {
        Account cached=(Account)session.getAttribute("user");
        if(path.equals("Login") && post){
            String role=Account.role(in.get("status"));
            Account a=Account.load(db,role,in.code("num",12),in.raw("password"),null,false);
            db.audit(a,"登录",a.id,"");
            return new Result(a,a.mustChange?"请先更改初始密码，原密码为本次登录所用密码。":"");
        }
        if(cached==null){
            if(!path.isEmpty()&&!path.equals("Login"))throw new Problem(401,"请先登录。");
            return new Result(new Page(db,null,"Login",csrf,in));
        }
        Account user=Account.load(db,cached.role,cached.id,null,cached.version,post);
        if(path.isEmpty()||path.equals("Login"))return new Result(user.home(),"");
        if(user.mustChange && !user.passwordPath().equals(path)){
            if(post)throw new Problem(403,"首次登录需先更新密码。");
            return new Result(user.passwordPath(),"请先更新初始密码。");
        }
        checkRoute(user,path);
        if(post){
            if(user.passwordPath().equals(path))return new Result(user.changePassword(db,in),"密码已更新。");
            String note=write(db,user,path,in);
            String next=targets.getOrDefault(path,path);
            if(path.equals("TeaIn"))next+="?section="+url(in.get("section"));
            return new Result(next,note);
        }
        Page page=new Page(db,user,path,csrf,in);
        page.termText=page.termLabel();
        if(user.passwordPath().equals(path)){
            page.heading(user.mustChange?"首次登录 · 更新密码":"修改密码","新密码至少 10 位。修改成功后，其他设备上的旧会话将失效。");
            page.add("<div class='form-panel'><span class='signet'>"+icon("lock")+"</span><h2>账号安全</h2>"+page.begin(path)+pass("oldPassword","原密码",true)+newPasswords()+submit("保存新密码")+"</form></div>");
        } else if(path.equals("Workspace")){
            new Workspace(page).show();
        } else if(path.equals("SystemIntro")){
            page.heading("系统说明","学生选课管理系统 · "+page.termLabel());
            page.add("<article class='guide'><h2>选课与退课</h2><p>每门课每学期只能选择一个教学班。系统检查余量、上课时段、已获学分和本学期学分上限。已有成绩的课程不能退选。</p>"
                +"<h2>学分与成绩</h2><p>最终成绩取原成绩与有效补考、重修分数的最高值。达到 60 分获得学分，同一课程仅计一次。未录入的成绩暂不参与排名或均绩计算。</p>"
                +"<h2>学分绩点</h2><p>及格课程的绩点为 1 + (成绩 − 60) × 0.1，不及格计 0。按课程认定学分加权，多次修读取最高分。</p>"
                +"<h2>历史记录</h2><p>账号停用、教学班停开或归档后，已产生的成绩与记录保留。登记与更正操作均可追溯。</p></article>");
        } else if(path.endsWith("Report")) new Reports(page).show();
        else if(user.role.equals("STUDENT")) new StudentPages(page).show();
        else if(user.role.equals("TEACHER")) new TeacherPages(page).show();
        else new AdminPages(page).show();
        return new Result(page);
    }
    private String write(Db db,Account a,String path,Input in)throws SQLException{
        EnrollmentService enroll=new EnrollmentService(db,a);
        GradeService grades=new GradeService(db,a);
        AdminService admin=new AdminService(db,a,in);
        switch(path){
            case "StuChoose":return enroll.choose(in.code("section",15));
            case "StuCourse":return enroll.drop(in.code("section",15));
            case "TeaSetup":return enroll.open(in);
            case "TeaCourse":return enroll.cancel(in.code("section",15),in.version());
            case "TeaIn":return grades.save(in);
            case "AdmSection":return enroll.configure(in);
            case "AdmTerm":return admin.semester();
            case "AdmAdminAdd":return admin.administrator();
            case "AdmSAdd":case "StuSChange":return admin.student(path.endsWith("Add"));
            case "AdmTAdd":case "AdmTChange":return admin.teacher(path.endsWith("Add"));
            case "AdmCAdd":case "AdmCChange":return admin.course(path.endsWith("Add"));
            case "AdmCollegeAdd":case "AdmCollegeChange":return admin.college(path.endsWith("Add"));
            case "AdmClassAdd":return admin.addClass();
            case "AdmMajorAdd":case "AdmMajorChange":return admin.major(path.endsWith("Add"));
            case "AdmSDelete":case "AdmTDelete":case "AdmCDelete":case "AdmCollegeDelete":case "AdmMajorDelete":return admin.status(path);
            case "AdmRewardPunishmentAdd":return admin.reward("create");
            case "AdmRewardPunishmentChange":return admin.reward("edit");
            case "AdmRewardPunishmentDelete":return admin.reward("void");
            case "AdmMakeupRetakeAdd":return grades.resit(in,"create");
            case "AdmMakeupRetakeChange":return grades.resit(in,"edit");
            case "AdmMakeupRetakeDelete":return grades.resit(in,"void");
            default:throw new Problem(405,"此页面只支持查询。");
        }
    }
    private static void redirect(HttpServletRequest req,HttpServletResponse res,String target){
        res.setStatus(303);
        res.setHeader("Location",req.getContextPath()+"/"+target);
    }
    private static void render(HttpServletRequest req,HttpServletResponse res,Page page)throws IOException,ServletException {
        req.setAttribute("page",page);
        req.setAttribute("termLabel",page.termText);
        req.getRequestDispatcher("/WEB-INF/screen.jsp").forward(req,res);
    }
    @Override public void doFilter(ServletRequest request,ServletResponse response,FilterChain chain)throws IOException,ServletException{
        HttpServletRequest req=(HttpServletRequest)request;
        HttpServletResponse res=(HttpServletResponse)response;
        req.setCharacterEncoding("UTF-8");
        res.setHeader("X-Content-Type-Options","nosniff");
        res.setHeader("Referrer-Policy","same-origin");
        res.setHeader("X-Frame-Options","DENY");
        res.setHeader("Content-Security-Policy","default-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; form-action 'self'; img-src 'self' data:; font-src 'self' data:");
        String path=req.getServletPath();
        if(path.startsWith("/assets/")){chain.doFilter(req,res);return;}
        res.setContentType("text/html;charset=UTF-8");
        res.setHeader("Cache-Control","no-store, private");
        String pagePath=path.startsWith("/")?path.substring(1):path;
        if(pagePath.equals("index.jsp"))pagePath="";
        final String route=pagePath;
        HttpSession session=req.getSession(true);
        final String csrf=token(session);
        boolean post="POST".equals(req.getMethod());
        Input input=new Input(req);
        Problem problem;
        try{
            if(!post && !"GET".equals(req.getMethod()))throw new Problem(405,"不支持的请求方式。");
            if(post&&!csrf.equals(input.raw("csrf")))throw new Problem(403,"页面已过期，请刷新后重试。");
            if("logout".equals(route)&&post){
                session.invalidate();redirect(req,res,"");return;
            }
            if(!route.isEmpty()&&!route.equals("Login")&&!access.containsKey(route))throw new Problem(404,"页面不存在。");
            if(!post&&targets.containsKey(route))throw new Problem(405,"请从页面表单提交操作。");
            Result result=Db.transaction(pool,db->transact(db,session,input,route,post,csrf));
            if(result.page!=null){
                Object flash=session.getAttribute("notice");
                if(flash!=null){result.page.notice=flash.toString();session.removeAttribute("notice");}
                render(req,res,result.page);
            }else{
                HttpSession dest=session;
                if(result.login!=null){
                    session.invalidate();
                    dest=req.getSession(true);
                    dest.setAttribute("user",result.login);
                    token(dest);
                }
                if(result.notice!=null&&!result.notice.isEmpty())dest.setAttribute("notice",result.notice);
                redirect(req,res,result.next);
            }
            return;
        }catch(Problem e){problem=e;}
        catch(SQLException e){
            if(e.getErrorCode()==1062)problem=new Problem(409,"已存在相同编号或重复记录，请核对后重试。");
            else if(e.getErrorCode()==1213||e.getErrorCode()==1205)problem=new Problem(409,"其他人正在操作这条记录，请刷新重试。");
            else if(e.getSQLState()!=null && e.getSQLState().startsWith("23"))problem=new Problem(409,"该操作与关联记录冲突，请核对录入信息。");
            else {LOG.log(Level.SEVERE,"Database operation failed in "+route,e);problem=new Problem(500,"数据库操作未完成，请稍后重试。");}
        }catch(Exception e){LOG.log(Level.SEVERE,"Unable to serve "+route,e);problem=new Problem(500,"暂时无法显示该页面，请重新打开。");}
        res.setStatus(problem.status);
        if(problem.status==401)session.removeAttribute("user");
        Account a=(Account)session.getAttribute("user");
        Page error=new Page(null,a,route,csrf,input);
        error.problem=problem.getMessage();
        if(a!=null){
            error.heading("操作未完成","请核对以下提示。");
            String back=post&&access.containsKey(route)?targets.getOrDefault(route,route):a.home();
            error.add(link(back,"返回页面")+" "+link(a.home(),"返回首页"));
        }
        if(!res.isCommitted()) render(req,res,error);
    }
}

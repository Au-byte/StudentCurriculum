package studentCurriculum;

import java.math.BigDecimal;
import java.net.URLEncoder;
import java.sql.SQLException;
import java.util.*;
import studentCurriculum.Db.Row;

/** Shared presentation helpers. Table cells, form values and messages are escaped here. */
public class Page {
    public final Account actor;
    public final String path,token;
    public final StringBuilder body=new StringBuilder();
    public String termText="",title="",intro="",notice="",problem="";
    final Db db;
    final Input in;
    private int serial=0;
    private final StringBuilder dialogs=new StringBuilder();
    private Row current;
    public Page(Db db,Account a,String path,String token,Input in) {
        this.db=db;actor=a;this.path=path;this.token=token;this.in=in;
    }
    public static String e(Object value){
        return value==null?"":String.valueOf(value).replace("&","&amp;").replace("<","&lt;")
            .replace(">","&gt;").replace("\"","&quot;").replace("'","&#39;");
    }
    static String url(String s){
        try{return URLEncoder.encode(s,"UTF-8");}catch(java.io.UnsupportedEncodingException ex){throw new AssertionError(ex);}
    }
    public String pageAction="";
    private String pendingPager="";
    private final StringBuilder summary=new StringBuilder();
    public String html(){
        boolean panel=!path.equals("Workspace")&&!path.endsWith("Report")&&!path.endsWith("CPassword")&&!path.equals("SystemIntro");
        return summary.toString()+(panel?"<div class='sheet'>":"")+body+(panel?"</div>":"")+dialogs;
    }
    void heading(String t,String description){title=t;intro=description;}
    void add(String html){body.append(html);}
    public static String icon(String name){
        return "<svg class='glyph' aria-hidden='true' focusable='false'><use href='assets/icons.svg?v=5#"+e(name)+"'></use></svg>";
    }
    public static String initial(String name){
        return name.isEmpty()?"":e(name.substring(0,name.offsetByCodePoints(0,1)));
    }
    static String hint(String s){return "<p class='hint'>"+e(s)+"</p>";}
    static String badge(String text,boolean ok){
        String tone=ok?"good":"muted";
        if(Arrays.asList("待录入","待首次改密","待安排","可录入","超学分","未排课").contains(text))tone="warn";
        if(Arrays.asList("未通过","时间冲突","已满","不及格").contains(text))tone="bad";
        if("当前学期".equals(text))tone="blue";
        return "<span class='tag "+tone+"'>"+e(text)+"</span>";
    }
    static String empty(String message){
        return "<div class='empty-state'><img src='assets/empty.svg?v=5' alt='' width='108' height='78'><p>"+e(message)+"</p></div>";
    }
    static String hidden(String name,Object v){return "<input type='hidden' name='"+e(name)+"' value='"+e(v)+"'>";}
    static String field(String name,String label,Object v,String type,String attrs){
        return "<label>"+e(label)+"<input type='"+type+"' name='"+name+"' value='"+e(v)+"' "+attrs+"></label>";
    }
    static String text(String key,String label,String v,int maxlength){
        return field(key,label,v,"text","required maxlength='"+maxlength+"'");
    }
    static String opt(String key,String label,String v,int maxlength){
        return field(key,label,v,"text","maxlength='"+maxlength+"'");
    }
    static String numeric(String key,String label,Object v,int min,int max){
        return field(key,label,v,"number","required min='"+min+"' max='"+max+"' step='1'");
    }
    static String pass(String key,String label,boolean current){
        return field(key,label,"","password","required "+(current?"autocomplete='current-password'":"minlength='10' autocomplete='new-password'")+" maxlength='128'");
    }
    static String newPasswords(){return pass("newPassword","新密码（至少 10 位）",false)+pass("confirmPassword","确认新密码",false);}
    static String option(String value,String label,String selected){
        return "<option value='"+e(value)+"'"+(value.equals(selected)?" selected":"")+">"+e(label)+"</option>";
    }
    static String select(String key,String label,String value,String... values){
        StringBuilder s=new StringBuilder("<label>"+e(label)+"<select required name='"+key+"'>");
        for(String v:values)s.append(option(v,v,value));
        return s.append("</select></label>").toString();
    }
    static String options(String key,String label,String current,List<Row> rows,String none){
        StringBuilder s=new StringBuilder("<label>"+e(label)+"<select name='"+key+"' "+(none==null?"required":"")+">");
        if(none!=null)s.append(option("",none,current));
        for(Row r:rows)s.append(option(r.s("id"),r.s("label"),current));
        return s.append("</select></label>").toString();
    }
    static String submit(String name){return "<button type='submit' class='primary'>"+e(name)+"</button>";}
    static String link(String path,String text){return "<a class='button' href='"+e(path)+"'>"+e(text)+"</a>";}
    String begin(String action){return "<form action='"+e(action)+"' method='post'>"+hidden("csrf",token)+hidden("returnTo",path);}
    String button(String path,String label,String fields,String confirm){
        return begin(path)+fields+"<button type='submit' class='small"+(confirm.isEmpty()?"":" danger")+"'"+
            (confirm.isEmpty()?"":" data-confirm='"+e(confirm)+"'")+">"+e(label)+"</button></form>";
    }
    String dialog(String label,String title,String action,String content){
        String id="box"+(++serial);
        dialogs.append("<dialog id='"+id+"' aria-labelledby='"+id+"-label'>"+begin(action)
            +"<header><h2 id='"+id+"-label'>"+e(title)+"</h2><button type='button' data-close aria-label='关闭'>×</button></header>"
            +"<div class='fields'>"+content+"</div><footer><button type='button' data-close>取消</button>"+submit("保存")+"</footer></form></dialog>");
        boolean create=label.startsWith("新增")||label.startsWith("登记");
        return "<button class='"+(create?"primary":label.equals("作废")?"small danger":"small")+"' type='button' data-dialog='"+id+"'>"+(create?icon("plus"):"")+e(label)+"</button>";
    }
    String details(String label,String title,String content){
        String id="box"+(++serial);
        dialogs.append("<dialog class='read-detail' id='"+id+"' aria-labelledby='"+id+"-label'>"
            +"<header><h2 id='"+id+"-label'>"+e(title)+"</h2><button type='button' data-close aria-label='关闭'>×</button></header>"
            +"<div class='detail-body'>"+content+"</div></dialog>");
        return "<button class='small' type='button' data-dialog='"+id+"'>"+e(label)+"</button>";
    }
    static String termName(int t){return t==1?"上学期":"下学期";}
    Row current() throws SQLException {
        if(current==null)current=db.need("SELECT *,学期+0 期,IF(学期=1,'上学期','下学期') 学期名,NOW() BETWEEN 选课开始 AND 选课截止 开放 FROM 学期 WHERE 当前=1");
        return current;
    }
    String termLabel() throws SQLException {return current().s("学年")+" · "+current().s("学期名");}
    void bar(String title,String controls){add("<div class='bar'><h2>"+e(title)+"</h2><div class='actions'>"+controls+"</div></div>");}
    void filters(String controls){ filters(controls,""); }
    void filters(String controls,String tabs){
        add("<div class='toolbar'>"+tabs+"<form class='filters' action='"+e(path)+"' method='get'>"
            +(tabs.isEmpty()?"":hidden("state",in.get("state")))+controls+
            "<button class='primary' type='submit'>"+icon("search")+"查询</button>"+link(path,"重置")+"</form></div>");
    }
    String tabs(String title,String... states){
        String state=in.get("state");
        if(!state.isEmpty()&&!Arrays.asList(states).contains(state))throw new Problem("请选择有效的筛选条件。");
        StringBuilder b=new StringBuilder("<div class='switches' role='group' aria-label='状态筛选'>");
        for(int i=-1;i<states.length;i++){
            String value=i<0?"":states[i];
            String href=path+"?state="+url(value);
            for(String k:new String[]{"q","college","year"})if(!in.get(k).isEmpty())href+="&"+k+"="+url(in.get(k));
            b.append("<a href='"+e(href)+"'"+(state.equals(value)?" aria-current='true'":"")+">"+e(i<0?title:value)+"</a>");
        }
        return b.append("</div>").toString();
    }
    String search(){
        String placeholder;
        switch(path){
            case "AdmTeacher":placeholder="编号、姓名、职称或学院";break;
            case "AdmStudent":placeholder="学号、姓名、班级或身份证号";break;
            case "AdmSection":placeholder="开课编号、课程、教师或学年";break;
            case "AdmAudit":placeholder="操作人、操作或对象";break;
            case "StuChoose":placeholder="课程编号、课程名称或教师";break;
            case "AdmRewardPunishment":placeholder="学号、姓名、类型或名称";break;
            case "AdmMakeupRetake":placeholder="学号、姓名、课程或状态";break;
            default:placeholder="输入编号或名称";
        }
        return "<label class='keyword'><span class='sr-only'>关键词</span><input type='search' name='q' value='"+e(query())
            +"' maxlength='60' placeholder='"+e(placeholder)+"'></label>";
    }
    String query(){String q=in.get("q");return q.substring(0,Math.min(60,q.length()));}
    String pattern(){return "%"+query().replace("!","!!").replace("%","!%").replace("_","!_")+"%";}
    void profile(Row row){
        add("<dl class='facts'>");
        for(Map.Entry<String,String> v:row.entrySet())add("<div><dt>"+e(v.getKey())+"</dt><dd>"+(v.getValue().isEmpty()?"—":e(v.getValue()))+"</dd></div>");
        add("</dl>");
    }
    void metrics(Row row){
        summary.append("<section class='metrics' aria-label='数据概览'>");
        for(Map.Entry<String,String> v:row.entrySet()){
            String k=v.getKey();
            String symbol=k.contains("绩点")?"chart":k.contains("待")?"clock":k.contains("学分")?"award":
                k.contains("学生")?"users":k.contains("上限")?"target":"book";
            summary.append("<div><span class='metric-icon'>"+icon(symbol)+"</span><div><span>"+e(k)
                +"</span><strong>"+e(v.getValue())+"</strong></div></div>");
        }
        summary.append("</section>");
    }
    interface Action { String render(Row r); }
    private String label(String col){
        switch(col){
            case "学期名":return "学期";
            case "人数容量":return "人数 / 容量";
            case "学期组合":return "学年学期";
            case "学分学时":return "学分 / 学时";
            case "教师组合":return "任课教师";
            case "课程组合":return "课程名称";
            case "教学班组合":return "课程 / 开课编号";
            case "学生组合":return "姓名 / 学号";
            case "专业组合":return "专业 / 学院";
            case "性别年龄":return "性别 / 年龄";
            default:return col;
        }
    }
    private static String pair(String main,String extra){
        return "<span class='pair'>"+e(main)+"<small>"+e(extra)+"</small></span>";
    }
    private static String avatar(String name,String id){
        return "<span class='avatar hue-"+Math.floorMod(id.hashCode(),5)+"' aria-hidden='true'>"+initial(name)+"</span>";
    }
    private String cell(Row row,String col){
        String v=row.s(col);
        switch(col){
            case "学生组合":return "<span class='person'>"+avatar(row.s("姓名"),row.s("学号"))+pair(row.s("姓名"),row.s("学号"))+"</span>";
            case "教师组合":return pair(row.s("任课教师"),row.s("职称"));
            case "课程组合":return pair(row.s("课程名称"),row.s("课程编号"));
            case "教学班组合":return pair(row.s("课程名称"),row.s("开课编号"));
            case "学期组合":return e(row.s("学年"))+" "+e(row.s("学期"));
            case "学分学时":return e(row.s("学分"))+" / "+e(row.s("学时"));
            case "性别年龄":return e(row.s("性别"))+" / "+e(row.s("年龄"));
            case "专业组合":return pair(row.s("专业名称"),row.s("学院名称"));
            case "状态":case "当前":
                return badge(v,Arrays.asList("已通过","正常","在用","当前学期","已录入","开放","通过","已完成").contains(v));
            case "姓名":
                if(path.equals("AdmTeacher"))return "<span class='person'>"+avatar(v,row.s("教师编号"))+e(v)+"</span>";
                break;
            case "余量":
                return "<strong class='seats "+(row.n(col)<=0?"bad":row.n(col)<=5?"warn":"good")+"'>"+e(v)+"</strong>";
            case "上课时间":
                if("未排课".equals(v))return badge(v,false);
                if(!row.s("冲突课程").isEmpty())return "<span class='bad'>"+pair(v,"与《"+row.s("冲突课程")+"》冲突")+"</span>";
                break;
            case "已选人数":case "人数容量":
                return "<span class='capacity'>"+e(v)+"<progress value='"+row.n("人数")+"' max='"+row.n("容量")
                    +"' aria-label='选课人数 "+e(v)+"'></progress></span>";
            case "最终成绩":
                if(!v.isEmpty())return "<strong"+(row.number(col).compareTo(BigDecimal.valueOf(60))<0?" class='bad'":"")+">"+e(v)+"</strong>";
                break;
            case "选课开始":case "选课截止":case "退课截止":case "录分截止":case "时间":
                if(v.length()>11)return pair(v.substring(0,10),v.substring(11));
                break;
        }
        return v.isEmpty()?"<span class='dim'>—</span>":e(v);
    }
    void table(List<Row> rows,String columns,Action actions){
        String[] names=columns.split(",");
        StringBuilder out=new StringBuilder("<div tabindex='0' class='table-wrap'><table aria-label='"+e(title)+"'><thead><tr>");
        for(String name:names)out.append("<th scope='col'>"+e(label(name))+"</th>");
        if(actions!=null)out.append("<th scope='col' class='buttons'>"+(path.equals("TeaIn")?"录入分数":"操作")+"</th>");
        out.append("</tr></thead><tbody>");
        if(rows.isEmpty()){
            String message=query().isEmpty()&&in.get("state").isEmpty()?"暂无记录":"没有符合条件的记录，请调整筛选条件。";
            out.append("<tr><td class='empty' colspan='"+(names.length+(actions!=null?1:0))+"'>"+empty(message)+"</td></tr>");
        }
        for(Row row:rows){
            out.append("<tr>");
            for(String col:names){
                out.append("<td data-col='"+e(label(col))+"'>").append(cell(row,col)).append("</td>");
            }
            if(actions!=null)out.append("<td class='buttons'><div class='actions'>"+actions.render(row)+"</div></td>");
            out.append("</tr>");
        }
        add(out.append("</tbody></table></div>").append(pendingPager).toString());
        pendingPager="";
    }
    void table(List<Row> rows,String columns){table(rows,columns,null);}
    int pageNo(){
        return in.get("page").isEmpty()?1:in.integer("page",1,1000000);
    }
    private String pageLink(int n){
        StringBuilder s=new StringBuilder(path+"?page="+n);
        for(String key:new String[]{"year","term","q","report","college","section","sort","class","state","kind"}){
            if(!in.get(key).isEmpty()) s.append("&"+key+"="+url(in.get(key)));
        }
        return s.toString();
    }
    private String pageAnchor(int page,int target,String text,String title){
        if(page==target)return "<span aria-current='page'>"+target+"</span>";
        return "<a href='"+e(pageLink(target))+"' aria-label='"+e(title)+"'>"+text+"</a>";
    }
    List<Row> paged(String sql,Object... args) throws SQLException {
        int page=pageNo(),limit=20;
        List<Object> values=new ArrayList<>(Arrays.asList(args));
        values.add(limit+1); values.add((page-1)*limit);
        List<Row> rows=db.rows(sql+" LIMIT ? OFFSET ?",values.toArray());
        boolean more=rows.size()>limit;
        if(more)rows.remove(limit);
        int total=more||page>1?db.count("SELECT COUNT(*) FROM ("+sql+") filtered",args):rows.size();
        int last=Math.max(1,(total+limit-1)/limit);
        StringBuilder b=new StringBuilder("<div class='pager'><span>共 "+total+" 条</span>");
        if(last>1||page>1){
            b.append("<div class='pages' role='group' aria-label='分页'>");
            if(page>1)b.append(pageAnchor(page,Math.min(page-1,last),icon("left"),"上一页"));
            int first=Math.max(1,Math.min(last-4,page-2)),end=Math.min(last,first+4);
            if(first>1)b.append(pageAnchor(page,1,"1","第 1 页")+(first>2?"<i>…</i>":""));
            for(int i=first;i<=end;i++)b.append(pageAnchor(page,i,""+i,"第 "+i+" 页"));
            if(end<last)b.append((end+1<last?"<i>…</i>":"")+pageAnchor(page,last,""+last,"第 "+last+" 页"));
            if(page<last)b.append(pageAnchor(page,page+1,icon("right"),"下一页"));
            b.append("</div>");
        }
        pendingPager=b.append("</div>").toString();
        return rows;
    }
}

package studentCurriculum;

import java.io.Serializable;
import java.sql.SQLException;
import java.util.*;
import static studentCurriculum.Problem.*;
import studentCurriculum.Db.Row;

public final class Account implements Serializable {
    public final String role,id,name;
    public final int version;
    public final boolean mustChange;
    private final Set<String> grants;
    private Account(String role,Row row,Set<String> grants){
        this.role=role; this.grants=grants;
        id=row.s("编号"); name=row.s("名称"); version=row.n("密码版本"); mustChange=row.yes("需改密");
    }
    public String title(){return "ADMIN".equals(role)?"管理员":"TEACHER".equals(role)?"教师":"学生";}
    public String passwordPath(){return "ADMIN".equals(role)?"AdmCPassword":"TEACHER".equals(role)?"TeaCPassword":"StuCPassword";}
    public String home(){return mustChange?passwordPath():"Workspace";}
    public boolean has(String permission){return grants.contains(permission);}
    static String[] table(String role){
        switch(role) {
            case "ADMIN": return new String[]{"管理员","管理员编号","管理员编号"};
            case "STUDENT": return new String[]{"学生","学号","姓名"};
            case "TEACHER": return new String[]{"教师","教师编号","姓名"};
            default: throw new Problem(403,"请选择身份。");
        }
    }
    static String role(String status){
        switch(status){case "管理员":return "ADMIN"; case "教师":return "TEACHER";case "学生":return "STUDENT";default:throw new Problem("请选择身份。");}
    }
    static Account load(Db db,String role,String id,String password,Integer version,boolean write) throws SQLException {
        String[] t=table(role);
        String sql="SELECT "+t[1]+" 编号,"+t[2]+" 名称,需改密,密码版本"+(password!=null?",登录密码":"")+" FROM "+t[0]+" WHERE "+t[1]+"=? AND 在用=1";
        Row row=db.one(sql+(write?" FOR UPDATE":""),id);
        if(password!=null){
            if(row==null || !Passwords.matches(password,row.s("登录密码"))) throw new Problem(401,"账号、密码或所选身份不正确，或账号已停用。");
        } else if(row==null || version==null || row.n("密码版本")!=version) {
            throw new Problem(401,"登录已失效，请重新登录。");
        }
        Set<String> grant=new HashSet<>();
        for(Row g:db.rows("SELECT 权限编号 FROM 角色权限 WHERE 角色编号=?",role)) grant.add(g.s("权限编号"));
        return new Account(role,row,grant);
    }
    Account changePassword(Db db,Input in) throws SQLException {
        String[] t=table(role);
        String old=in.raw("oldPassword"), next=in.newPassword();
        String hash=db.need("SELECT 登录密码 FROM "+t[0]+" WHERE "+t[1]+"=? FOR UPDATE",id).s("登录密码");
        require(Passwords.matches(old,hash),"原密码不正确。");
        require(!old.equals(next),"新密码不能与原密码相同。");
        changed(db.update("UPDATE "+t[0]+" SET 登录密码=?,需改密=0,密码版本=密码版本+1 WHERE "+t[1]+"=? AND 密码版本=?",Passwords.hash(next),id,version));
        db.audit(this,"修改密码",id,"");
        return load(db,role,id,null,version+1,false);
    }
}

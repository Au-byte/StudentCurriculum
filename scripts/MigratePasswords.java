import java.sql.*;
import studentCurriculum.Passwords;

// Local administration tool only. Never deploy this class to WEB-INF.
public final class MigratePasswords {
    public static void main(String[] args) throws Exception {
        if((args.length!=3 && (args.length!=4 || !args[3].equals("--init-admin"))) || !args[0].matches("[a-zA-Z0-9_]+") || !args[1].matches("[0-9]{1,5}"))
            throw new IllegalArgumentException("Use: database port adminUser");
        String url="jdbc:mysql://127.0.0.1:"+args[1]+"/"+args[0]+"?characterEncoding=UTF-8&serverTimezone=Asia/Shanghai&sslMode=PREFERRED";
        try(Connection c=DriverManager.getConnection(url,args[2],System.getenv("MYSQL_PWD"))) {
            c.setAutoCommit(false);
            try {
                if(args.length==4) {
                    String first=System.getenv("SCS_FIRST_PASSWORD");
                    if(first==null || first.trim().isEmpty() || first.length()<10 || first.length()>128)
                        throw new IllegalArgumentException("Set SCS_FIRST_PASSWORD for new installations");
                    try (PreparedStatement p=c.prepareStatement("INSERT INTO 管理员(管理员编号,登录密码,需改密) VALUES('A001',?,1)")) {
                        p.setString(1,Passwords.hash(first));
                        if(p.executeUpdate()!=1) throw new IllegalStateException("Initial admin creation failed");
                    }
                    c.commit();
                    System.out.println("Administrator A001 initialized. Password change is required.");
                    return;
                }
                int n=0;
                for(String[] t:new String[][]{{"学生","学号"},{"教师","教师编号"},{"管理员","管理员编号"}}) {
                    String q="SELECT "+t[1]+",登录密码 FROM "+t[0]+" FOR UPDATE";
                    try(Statement s=c.createStatement(); ResultSet r=s.executeQuery(q);
                        PreparedStatement w=c.prepareStatement("UPDATE "+t[0]+" SET 登录密码=?,需改密=1 WHERE "+t[1]+"=?")) {
                        while(r.next()) {
                            String old=r.getString(2);
                            if(Passwords.encoded(old)) continue;
                            if(old.isEmpty() || old.startsWith("$argon")) throw new IllegalStateException("Unsupported stored password format");
                            String hash=Passwords.hash(old);
                            if(!Passwords.matches(old,hash)) throw new IllegalStateException("Hash verification failed");
                            w.setString(1,hash); w.setString(2,r.getString(1));
                            if(w.executeUpdate()!=1) throw new IllegalStateException("Account changed during migration");
                            n++;
                        }
                    }
                }
                c.commit();
                System.out.println("Accounts migrated and verified: "+n);
            } catch(Exception e) { c.rollback(); throw e; }
        }
    }
}

package studentCurriculum;

import java.sql.*;
import java.util.*;
import java.math.BigDecimal;
import javax.naming.InitialContext;
import javax.sql.DataSource;

/** One connection per business operation. Never share a JDBC connection between requests. */
public final class Db {
    public static class Row extends LinkedHashMap<String,String> {
        public String s(String name){return getOrDefault(name,"");}
        public int n(String name){return s(name).isEmpty()?0:Integer.parseInt(s(name));}
        public boolean yes(String name){return "1".equals(s(name)) || "true".equalsIgnoreCase(s(name));}
        public BigDecimal number(String name){return new BigDecimal(s(name));}
    }
    public interface Work<T> { T run(Db db) throws Exception; }
    private final Connection con;
    private Db(Connection con){this.con=con;}
    public static <T> T transaction(DataSource pool,Work<T> work) throws Exception {
        try(Connection c=pool.getConnection()){
            int level=c.getTransactionIsolation();
            boolean auto=c.getAutoCommit();
            // Counts following a row-lock wait must see the preceding commit.
            c.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
            c.setAutoCommit(false);
            try {
                T result=work.run(new Db(c));
                c.commit();
                return result;
            } catch(Exception | Error e) {
                try { c.rollback(); } catch(SQLException problem){e.addSuppressed(problem);}
                throw e;
            } finally {
                c.setAutoCommit(auto);
                c.setTransactionIsolation(level);
            }
        }
    }
    private void bind(PreparedStatement p,Object[] args) throws SQLException {
        for(int i=0;i<args.length;i++) p.setObject(i+1,args[i]);
        p.setQueryTimeout(20);
    }
    public int update(String sql,Object... args) throws SQLException {
        try(PreparedStatement p=con.prepareStatement(sql)){
            bind(p,args); return p.executeUpdate();
        }
    }
    public List<Row> rows(String sql,Object... args) throws SQLException {
        List<Row> rows=new ArrayList<>();
        try(PreparedStatement p=con.prepareStatement(sql)){
            bind(p,args);
            try(ResultSet rs=p.executeQuery()){
                ResultSetMetaData meta=rs.getMetaData();
                while(rs.next()){
                    Row row=new Row();
                    for(int i=1;i<=meta.getColumnCount();i++){
                        String value=rs.getString(i);
                        if(meta.getColumnType(i)==Types.BIT && value!=null) value=rs.getBoolean(i)?"1":"0";
                        if(meta.getColumnType(i)==Types.DECIMAL && value!=null) value=rs.getBigDecimal(i).stripTrailingZeros().toPlainString();
                        row.put(meta.getColumnLabel(i),value==null?"":value);
                    }
                    rows.add(row);
                }
            }
        }
        return rows;
    }
    public Row one(String sql,Object... args) throws SQLException {
        List<Row> r=rows(sql,args); return r.isEmpty()?null:r.get(0);
    }
    public Row need(String sql,Object... args) throws SQLException {
        Row row=one(sql,args);
        if(row==null) throw new Problem(404,"找不到对应记录，可能已变更。请刷新后重试。");
        return row;
    }
    public int count(String sql,Object... args) throws SQLException {
        return Integer.parseInt(need(sql,args).values().iterator().next());
    }
    public boolean exists(String sql,Object... args) throws SQLException { return one(sql,args)!=null; }
    public void audit(Account who,String action,String object,String note) throws SQLException {
        update("INSERT INTO 操作日志(角色,操作人,操作,对象,说明) VALUES(?,?,?,?,?)",who.role,who.id,action,object,note);
    }
    public void credits(String id) throws SQLException { update("CALL 更新已修学分(?)",id); }
}

package studentCurriculum;

/** A validation or business error whose message can safely be displayed. */
public final class Problem extends RuntimeException {
    public final int status;
    public Problem(String message) { this(422,message); }
    public Problem(int status,String message) { super(message); this.status=status; }
    static void require(boolean ok,String message) { if(!ok) throw new Problem(message); }
    static void allow(boolean ok) { if(!ok) throw new Problem(403,"没有权限执行此操作。"); }
    static void changed(int n) { if(n!=1) throw new Problem(409,"数据已变化，请刷新页面核对后重试。"); }
}

import java.sql.*;
import java.util.Random;
import javax.sql.XAConnection;
import javax.transaction.xa.XAResource;
import javax.transaction.xa.Xid;
import cubrid.jdbc.driver.*;

/* WT-1174 probe: leave an XA branch prepared (in doubt), then later recover and decide it.
 * usage: XaProbe <port> <db> setup|prepare|recover-rollback|recover-commit|select */
public class XaProbe {
    static String rnd(int n, long seed) {
        Random r = new Random(seed);
        String a = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
        StringBuilder sb = new StringBuilder(n);
        for (int i = 0; i < n; i++) sb.append(a.charAt(r.nextInt(a.length())));
        return sb.toString();
    }
    static Xid xid() {
        byte[] g = new byte[64]; byte[] b = new byte[64]; g[0] = 7; b[0] = 1;
        return new CUBRIDXid(0x1174, g, b);
    }
    static XAResource open(int port, String db, Connection[] out) throws Exception {
        CUBRIDXADataSource ds = new CUBRIDXADataSource();
        ds.setServerName("localhost"); ds.setDatabaseName(db);
        ds.setUser("dba"); ds.setPassword(""); ds.setPortNumber(port);
        XAConnection xc = ds.getXAConnection();
        out[0] = xc.getConnection();
        return xc.getXAResource();
    }
    public static void main(String[] args) throws Exception {
        int port = Integer.parseInt(args[0]); String db = args[1]; String mode = args[2];
        String url = "jdbc:cubrid:localhost:" + port + ":" + db + ":::";
        if (mode.equals("setup")) {
            Class.forName("cubrid.jdbc.driver.CUBRIDDriver");
            try (Connection c = DriverManager.getConnection(url, "dba", "")) {
                c.setAutoCommit(false);
                Statement s = c.createStatement();
                s.execute("create table t (a int primary key, b int, c varchar)");
                s.execute("create index t_b on t (b)");
                PreparedStatement p = c.prepareStatement("insert into t values (?, ?, ?)");
                for (int i = 1; i <= 4; i++) { p.setInt(1, i); p.setInt(2, i * 10); p.setString(3, rnd(40000, i)); p.executeUpdate(); }
                c.commit();
            }
        } else if (mode.equals("prepare")) {
            Connection[] cc = new Connection[1];
            XAResource xr = open(port, db, cc);
            Connection c = cc[0];
            c.setAutoCommit(false);
            Xid x = xid();
            xr.start(x, XAResource.TMNOFLAGS);
            Statement s = c.createStatement();
            int d = s.executeUpdate("delete from t where a = 1");
            int u = s.executeUpdate("update t set b = 222, c = 'short' where a = 2");
            int i = s.executeUpdate("insert into t values (5, 50, 'five')");
            xr.end(x, XAResource.TMSUCCESS);
            int prep = xr.prepare(x);
            System.out.println("deleted=" + d + " updated=" + u + " inserted=" + i + " prepare=" + prep);
            System.out.flush();
            Runtime.getRuntime().halt(0); /* leave the branch in doubt: no commit, no rollback, no close */
        } else if (mode.startsWith("recover-")) {
            Connection[] cc = new Connection[1];
            XAResource xr = open(port, db, cc);
            Xid[] xs = xr.recover(XAResource.TMSTARTRSCAN | XAResource.TMENDRSCAN);
            System.out.println("recovered xids=" + xs.length);
            for (Xid x : xs) {
                System.out.println("  formatId=" + Integer.toHexString(x.getFormatId()));
                if (mode.equals("recover-rollback")) xr.rollback(x); else xr.commit(x, false);
                System.out.println("  " + mode + " done");
            }
        } else if (mode.equals("select")) {
            Class.forName("cubrid.jdbc.driver.CUBRIDDriver");
            try (Connection c = DriverManager.getConnection(url, "dba", "")) {
                Statement s = c.createStatement();
                for (String q : new String[] {
                        "select a, b, length(c) from t order by a",
                        "select /*+ index_ss */ a, b from t where a >= 0 using index pk_t_a order by a",
                        "select a, b from t where b >= 0 using index t_b order by b" }) {
                    System.out.println("Q: " + q);
                    try (ResultSet r = s.executeQuery(q)) {
                        int cols = r.getMetaData().getColumnCount();
                        while (r.next()) { StringBuilder sb = new StringBuilder("  ");
                            for (int k = 1; k <= cols; k++) sb.append(r.getString(k)).append(' ');
                            System.out.println(sb); }
                    }
                }
            }
        }
    }
}

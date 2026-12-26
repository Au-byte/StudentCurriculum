package studentCurriculum;

import java.util.*;
import java.math.BigDecimal;
import java.time.*;
import java.time.format.DateTimeParseException;
import javax.servlet.http.HttpServletRequest;
import static studentCurriculum.Problem.require;

final class Input {
    final HttpServletRequest request;
    Input(HttpServletRequest r){request=r;}
    String raw(String key){String s=request.getParameter(key); return s==null?"":s;}
    String get(String key){return raw(key).trim();}
    String get(String key,String fallback){return get(key).isEmpty()?fallback:get(key);}
    String[] all(String key){String[] a=request.getParameterValues(key);return a==null?new String[0]:a;}
    String optional(String key,int max){
        String s=get(key);
        require(s.length()<=max && !s.contains("\0"),"内容过长或含有无效字符。");
        return s.isEmpty()?null:s;
    }
    String text(String key,int max) {
        String value=optional(key,max);
        require(value!=null,"请完整填写必填项。");return value;
    }
    String code(String key,int max){
        String s=text(key,max);
        require(s.matches("[A-Za-z0-9_-]+"),"编号只允许字母、数字、下划线和短横线。");
        return s;
    }
    String choice(String key,String... possible){
        String s=get(key); require(Arrays.asList(possible).contains(s),"请选择有效选项。"); return s;
    }
    int integer(String key,int min,int max){
        try {
            int n=Integer.parseInt(get(key)); if(n>=min && n<=max)return n;
        } catch(NumberFormatException ignored) {}
        throw new Problem("请输入 "+min+" 到 "+max+" 之间的整数。");
    }
    int version(){return integer("version",0,Integer.MAX_VALUE);}
    BigDecimal number(String key,int scale,String min,String max){
        String s=get(key);
        require(s.length()<=12 && s.matches("[0-9]+(?:\\.[0-9]{1,"+scale+"})?"),"数值格式有误，最多保留 "+scale+" 位小数。");
        BigDecimal n=new BigDecimal(s);
        require(n.compareTo(new BigDecimal(min))>=0 && n.compareTo(new BigDecimal(max))<=0,"数值范围应为 "+min+" 至 "+max+"。");
        return n;
    }
    BigDecimal grade(String key){return number(key,3,"0","100");}
    int term(){return "上学期".equals(choice("term","上学期","下学期"))?1:0;}
    String year(){return Integer.toString(integer("year",1900,2200));}
    String date(String key){
        try { return LocalDate.parse(get(key)).toString(); }
        catch(DateTimeParseException e){ throw new Problem("请填写有效日期。"); }
    }
    LocalDateTime dateTime(String key){
        try { return LocalDateTime.parse(get(key)); }
        catch(DateTimeParseException e){ throw new Problem("请填写有效日期及时间。"); }
    }
    String newPassword(){
        String value=raw("newPassword");
        require(value.length()>=10 && value.length()<=128 && !value.trim().isEmpty(),"新密码需为 10 至 128 个字符。");
        require(value.equals(raw("confirmPassword")),"两次输入的新密码不一致。");return value;
    }
}

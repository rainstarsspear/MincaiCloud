package mincailink;
import java.util.*;
final class Team {
    final LinkedHashMap<UUID,Long> ready=new LinkedHashMap<>();
    final Set<UUID> allowed=new HashSet<>();
    UUID leader;
    int epoch;
    String group="";
    void pulse(UUID id,String name,long time){
        if(allowed.contains(id)&&!group.isEmpty()&&group.equals(name))ready.put(id,time);
    }
    boolean elect(long now){
        ready.values().removeIf(t->now-t>=8000);
        UUID first=ready.isEmpty()?null:ready.keySet().iterator().next();
        if(Objects.equals(first,leader))return false;
        leader=first;epoch++;return true;
    }
    boolean valid(UUID who,String version){
        return who.equals(leader)&&allowed.contains(who)&&Integer.toString(epoch).equals(version);
    }
}

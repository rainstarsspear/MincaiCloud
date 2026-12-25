package mincailink;
import net.minecraft.commands.arguments.StringArgument;
import net.fabricmc.api.DedicatedServerModInitializer;
import net.fabricmc.fabric.api.command.v2.CommandRegistrationCallback;
import net.fabricmc.fabric.api.event.lifecycle.v1.*;
import net.fabricmc.fabric.api.message.v1.ServerMessageEvents;

import net.minecraft.commands.*;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.network.chat.Component;
import java.util.*;
import java.util.concurrent.TimeUnit;
public final class Host implements DedicatedServerModInitializer {
    final Team team=new Team();
    MinecraftServer server;
    Station station;
    void stopDesktop(){
        if(station==null)return;
        var old=station;station=null;old.close();
        for(var id:old.clients.keySet()){team.ready.remove(id);team.allowed.remove(id);}
        team.allowed.removeAll(desktops);team.ready.keySet().removeAll(desktops);desktops.clear();
        refresh();
    }
    final Set<UUID> desktops=new HashSet<>();
    void launch(int port){
        stopDesktop();
        var bridge=new Station(team.group,(id,line)->server.execute(()->{
            if(station==null)return;
            if(line.equals("gone")){
                desktops.remove(id);team.allowed.remove(id);remove(id);return;
            }
            if(!station.clients.containsKey(id))return;
            desktops.add(id);team.allowed.add(id);receiveLine(id,line);
        }));
        station=bridge;
        Thread.startVirtualThread(()->{
            try{bridge.open(java.nio.file.Path.of("config","mincai-cloud"),port,false);}
            catch(Exception e){if(!bridge.closed){
                bridge.state="启动失败 "+e.getClass().getSimpleName();
                System.err.println("[MincaiLink] "+bridge.state+" "+e.getMessage());
                bridge.close();
            }}
        });
    }
    long next,period;
    int count;
    static long now(){return TimeUnit.NANOSECONDS.toMillis(System.nanoTime());}
    void show(UUID id,String text){
        Component c=Component.literal(text);
        if(id==null)server.getPlayerList().broadcastSystemMessage(c,false);
        else {var p=server.getPlayerList().getPlayer(id);if(p!=null)p.sendSystemMessage(c);}
    }
    void send(UUID id,String line){
        if(id==null)return;
        if(station!=null){
            var q=station.clients.get(id);
            if(q!=null){q.offer(line);return;}
        }
    }
    void refresh(){
        UUID old=team.leader;
        if(team.elect(now())){
            send(old,"idle");
            send(team.leader,"lead\t"+team.epoch);

            System.out.println("[MincaiLink] 当前转发 "+leader());
        }
    }
    String leader(){return team.leader==null?"暂停":"云端在线";}    void remove(UUID id){
        team.ready.remove(id);refresh();
    }
    void receiveLine(UUID id,String line){
        var a=line.split("\t",4);
        if(a[0].equals("off")){remove(id);return;}
        if(a[0].equals("ready")&&a.length==2){
            if(!team.allowed.contains(id)||!team.group.equals(a[1])||team.group.isBlank()){
                send(id,"reject");return;
            }
            boolean fresh=!team.ready.containsKey(id);
            team.pulse(id,a[1],now());refresh();
            if(fresh&&!id.equals(team.leader))send(id,"idle");
            return;
        }
        refresh();
        if(a.length!=4||!a[0].equals("wx")||!team.valid(id,a[1]))return;
        if(now()-period>=1000){period=now();count=0;}
        if(++count>8)return;
        if(a[2].equals("cloud")&&a[3].startsWith("[微信] ")&&a[3].length()<=270&&clean(a[3]).equals(a[3]))show(null,a[3]);
    }
    int admin(CommandSourceStack s,String action,String arg){
        if(s.withSource(s.getServer())!=s||s.getEntity()!=null){
            s.sendFailure(Component.literal("仅限服务器控制台"));return 0;
        }
        if(action.equals("stop")||action.equals("group")){
            if(action.equals("group")&&(arg.isBlank()||arg.length()>80||!clean(arg).equals(arg)))return 0;
            stopDesktop();for(var id:team.ready.keySet())send(id,"reject");
            team.ready.clear();team.allowed.clear();refresh();
            team.group=arg;
        }else if(action.equals("desktop")){
            if(arg.equals("off"))stopDesktop();
            else if(arg.equals("shared")&&!team.group.isEmpty())launch(-1);
            else{
                if(team.group.isEmpty()||!arg.matches("[0-9]{4,5}")||Integer.parseInt(arg)<1024||Integer.parseInt(arg)>65535){
                    s.sendFailure(Component.literal("请先设群，再输入 mincailink desktop shared"));return 0;
                }
                launch(Integer.parseInt(arg));
            }
        }s.sendSuccess(()->Component.literal("[MincaiLink] 群 "+team.group+" | 授权 "+(team.allowed.size()-desktops.size())+" | 就绪 "+team.ready.size()+" | 转发 "+leader()+" | Desktop "+(station==null?"关闭":station.state)),false);
        return 1;
    }
    public void onInitializeServer(){
        ServerLifecycleEvents.SERVER_STOPPING.register(s->stopDesktop()); ServerLifecycleEvents.SERVER_STARTED.register(s->{server=s;System.out.println("[MincaiLink] 2.0 控制台输入 mincailink group 群名");});


        ServerTickEvents.END_SERVER_TICK.register(s->{if(now()>=next){next=now()+500;refresh();}});
        ServerMessageEvents.CHAT_MESSAGE.register((m,p,b)->{
            if(m.isFullyFiltered()||!m.filterMask().isEmpty())return;
            refresh();
            if(team.leader==null)return; String text="[MC] <"+p.getName().getString()+"> "+clean(m.signedContent());
            if(text!=null){
                if(team.leader!=null)send(team.leader,"say\t"+team.epoch+"\t"+text);
                else show(p.getUUID(),"微信转发暂停，此条仅在游戏内显示");
            }
        });
        CommandRegistrationCallback.EVENT.register((dispatcher,reg,env)->{
            var root=Commands.literal("mincailink").executes(c->admin(c.getSource(),"status",""));
            root.then(Commands.literal("stop").executes(c->admin(c.getSource(),"stop","")));
            for(String op:List.of("group","desktop"))
                root.then(Commands.literal(op).then(Commands.argument("value",StringArgument.greedyString())
                    .executes(c->admin(c.getSource(),op,StringArgument.getString(c,"value").strip()))));
            dispatcher.register(root);
        });
    }
    static String clean(String s){return s.replaceAll("[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}§]"," ").strip();}
}

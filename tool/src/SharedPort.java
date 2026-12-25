package mincailink;
import io.netty.buffer.*;
import io.netty.channel.*;
import io.netty.handler.codec.*;
import io.netty.handler.ssl.SslHandler;
import io.netty.handler.timeout.ReadTimeoutHandler;
import javax.net.ssl.*;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;
import static java.nio.charset.StandardCharsets.UTF_8;

public final class SharedPort extends ByteToMessageDecoder {
    static volatile SharedPort.Config current;
    record Config(Station station,SSLContext tls,String secret){}
    private final Config cfg;
    private SharedPort(Config config){cfg=config;}
    public static void install(Channel channel){
        var c=current;
        if(c!=null&&!c.station.closed&&channel.pipeline().get("timeout")!=null)
            channel.pipeline().addAfter("timeout","mincailink-check",new SharedPort(c));
    }
    @Override protected void decode(ChannelHandlerContext ctx,ByteBuf in,List<Object> out){
        int n=in.readableBytes(),i=in.readerIndex();
        if(n==0)return;
        // A vanilla handshake uses a VarInt length followed by packet id zero.
        if(in.getUnsignedByte(i)==22&&(n==1||in.getUnsignedByte(i+1)==3)){
            if(n<6)return;
            if(in.getUnsignedByte(i+2)<=3&&in.getUnsignedByte(i+5)==1){
                Station s=cfg.station;
                if(cfg!=current||s.closed||!s.slots.tryAcquire()){in.skipBytes(n);ctx.close();return;}
                Channel ch=ctx.channel();
                s.shared.add(ch);
                ch.closeFuture().addListener(f->{s.shared.remove(ch);s.slots.release();});
                var engine=cfg.tls.createSSLEngine();
                engine.setUseClientMode(false);
                engine.setEnabledProtocols(new String[]{"TLSv1.3","TLSv1.2"});
                var p=ctx.pipeline();
                p.addAfter(ctx.name(),"mincailink-tls",new SslHandler(engine));
                p.addAfter("mincailink-tls","mincailink-timeout",new ReadTimeoutHandler(12));
                p.addAfter("mincailink-timeout","mincailink-lines",new LineBasedFrameDecoder(4096));
                p.addAfter("mincailink-lines","mincailink-app",new Link(cfg));
                if(s.closed){ctx.close();return;}
            }
        }
        // Netty transfers unread bytes to the next handler when this decoder is removed.
        ctx.pipeline().remove(this);
    }
    static final class Link extends SimpleChannelInboundHandler<ByteBuf>{
        final Station s;
        final String secret;
        final UUID id=UUID.randomUUID();
        final BlockingQueue<String> queue=new ArrayBlockingQueue<>(128);
        ScheduledFuture<?> pump;
        int phase,count,tick;
        long end;
        Link(Config cfg){s=cfg.station;secret=cfg.secret;}
        void write(ChannelHandlerContext ctx,String line){
            ctx.writeAndFlush(Unpooled.copiedBuffer(line+"\n",UTF_8)).addListener(ChannelFutureListener.CLOSE_ON_FAILURE);
        }
        @Override protected void channelRead0(ChannelHandlerContext ctx,ByteBuf buf){
            if(s.closed||buf.readableBytes()>4096){ctx.close();return;}
            String msg=buf.toString(UTF_8);
            if(phase==0){
                if(!MessageDigest.isEqual(msg.getBytes(UTF_8),secret.getBytes(UTF_8))){ctx.close();return;}
                phase=1;return;
            }
            if(phase==1){
                if(!msg.equals(s.group)){ctx.close();return;}
                phase=2;s.clients.put(id,queue);write(ctx,"ok");
                pump=ctx.executor().scheduleAtFixedRate(()->{
                    if(s.closed||!ctx.channel().isWritable()){ctx.close();return;}
                    for(int j=0;j<24;j++){String x=queue.poll();if(x==null)break;write(ctx,x);}
                    if(++tick>=20){write(ctx,"ping");tick=0;}
                },0,100,TimeUnit.MILLISECONDS);
                return;
            }
            long now=System.currentTimeMillis();
            if(now>=end){end=now+1000;count=0;}
            if(++count>24||msg.length()>1024){ctx.close();return;}
            if(msg.equals("ready"))s.callback.accept(id,"ready\t"+s.group);
            else if(msg.equals("lost"))s.callback.accept(id,"off");
            else if(msg.startsWith("wx\t"))s.callback.accept(id,msg);
        }
        @Override public void channelInactive(ChannelHandlerContext ctx){
            if(pump!=null)pump.cancel(false);
            if(s.clients.remove(id)!=null)s.callback.accept(id,"gone");
            ctx.fireChannelInactive();
        }
        @Override public void exceptionCaught(ChannelHandlerContext ctx,Throwable error){ctx.close();}
    }
}

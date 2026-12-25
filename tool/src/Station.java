package mincailink;
import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import javax.net.ssl.*;
import static java.nio.charset.StandardCharsets.UTF_8;

final class Station implements AutoCloseable {
    final ConcurrentMap<UUID,BlockingQueue<String>> clients=new ConcurrentHashMap<>();
    final Set<Socket> sockets=ConcurrentHashMap.newKeySet();
    final String group;
    final BiConsumer<UUID,String> callback;
    volatile ServerSocket listener;
    final Set<io.netty.channel.Channel> shared=ConcurrentHashMap.newKeySet();
    final Semaphore slots=new Semaphore(16);
    volatile boolean closed;
    volatile String state="准备中";
    Station(String group,BiConsumer<UUID,String> cb){this.group=group;callback=cb;}
    static String random(){
        byte[] b=new byte[32]; new SecureRandom().nextBytes(b);
        return HexFormat.of().formatHex(b);
    }
    void open(Path dir, int port,boolean test)throws Exception{
        Files.createDirectories(dir);
        Path key=dir.resolve("desktop.p12"),pass=dir.resolve("desktop.pass"),pair=dir.resolve("desktop.pair");
        if(!Files.exists(pass))Files.writeString(pass,random(),StandardOpenOption.CREATE_NEW);
        String pw=Files.readString(pass).strip();
        if(!Files.exists(key)){
            String exe=System.getProperty("os.name").startsWith("Windows")?"keytool.exe":"keytool";
            var pb=new ProcessBuilder(Path.of(System.getProperty("java.home"),"bin",exe).toString(),
                "-genkeypair","-alias","station","-storetype","PKCS12","-keystore",key.toString(),
                "-storepass:env","MINCAI_STORE","-keyalg","RSA","-keysize","3072","-validity","730","-dname","CN=MincaiLink");
            pb.environment().put("MINCAI_STORE",pw);
            var child=pb.redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD).start();
            if(!child.waitFor(30,TimeUnit.SECONDS)){child.destroyForcibly();throw new IOException("keytool timeout");}
            if(child.exitValue()!=0)throw new IOException("keytool failed");
        }
        var ks=KeyStore.getInstance("PKCS12");
        try(var in=Files.newInputStream(key)){ks.load(in,pw.toCharArray());}
        var km=KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
        km.init(ks,pw.toCharArray());
        var tls=SSLContext.getInstance("TLS");tls.init(km.getKeyManagers(),null,null);
        var digest=MessageDigest.getInstance("SHA-256");
        String pin=HexFormat.of().formatHex(digest.digest(ks.getCertificate("station").getEncoded()));
        if(!Files.exists(pair))Files.writeString(pair,pin+"."+random(),StandardOpenOption.CREATE_NEW);
        String code=Files.readString(pair).strip();
        if(!code.matches(pin+"\\.[0-9a-f]{64}"))throw new IOException("desktop.pair mismatch");
        String secret=code.substring(65);
        if(port==-1){
            synchronized(SharedPort.class){
                if(closed)return;
                SharedPort.current=new SharedPort.Config(this,tls,secret);
                state="共用游戏端口";
            }
            System.out.println("[MincaiLink] 已开启游戏端口共用，转发电脑密钥文件 "+pair);return;
        }
        var ss=tls.getServerSocketFactory().createServerSocket();
        listener=ss;
        try(ss){
            if(closed)return;
            ss.bind(test?new InetSocketAddress("127.0.0.1",port):new InetSocketAddress(port),8);
            state="已监听 "+ss.getLocalPort();
            System.out.println("[MincaiLink] Desktop "+state+"，配对文件 "+pair);
            while(!closed){
                Socket socket=ss.accept();
                if(closed||sockets.size()>=16){socket.close();continue;}
                sockets.add(socket);
                Thread.startVirtualThread(()->connect(socket,secret));
            }
        }
    }
    static String read(BufferedReader r)throws IOException{
        var line=new StringBuilder();
        for(int n=0;n<1024;n++){
            int c=r.read();if(c<0)throw new EOFException();
            if(c=='\n')return line.toString();
            if(c!='\r')line.append((char)c);
        }
        throw new IOException();
    }
    void connect(Socket socket,String secret){
        UUID id=UUID.randomUUID();
        try(socket){
            socket.setSoTimeout(10000);
            var r=new BufferedReader(new InputStreamReader(socket.getInputStream(),UTF_8));
            var out=new PrintWriter(socket.getOutputStream(),true,UTF_8);
            if(!MessageDigest.isEqual(read(r).getBytes(UTF_8),secret.getBytes(UTF_8))||!group.equals(read(r))||closed)return;
            var queue=new ArrayBlockingQueue<String>(128);
            clients.put(id,queue);
            out.println("ok");
            var writer=Thread.startVirtualThread(()->{
                try{
                    while(!closed&&!socket.isClosed()){
                        String next=queue.poll(2,TimeUnit.SECONDS);
                        out.println(next==null?"ping":next);
                        if(out.checkError())break;
                    }
                }catch(InterruptedException ignored){}
            });
            try{
                long end=0;int count=0;
                while(!closed){
                    String msg=read(r);
                    long now=System.currentTimeMillis();
                    if(now>=end){end=now+1000;count=0;}
                    if(++count>24)break;
                    if(msg.equals("ready"))callback.accept(id,"ready\t"+group);
                    else if(msg.equals("lost"))callback.accept(id,"off");
                    else if(msg.startsWith("wx\t"))callback.accept(id,msg);
                }
            }finally{writer.interrupt();}
        }catch(IOException ignored){}
        finally{sockets.remove(socket);if(clients.remove(id)!=null)callback.accept(id,"gone");}
    }
    void closeSocket(Socket s){try{s.close();}catch(IOException ignored){}}
    public void close(){
        synchronized(SharedPort.class){
            closed=true;
            if(SharedPort.current!=null&&SharedPort.current.station()==this)SharedPort.current=null;
        }
        shared.forEach(io.netty.channel.Channel::close);
        try{if(listener!=null)listener.close();}catch(IOException ignored){}
        sockets.forEach(this::closeSocket);
    }
}


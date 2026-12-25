import javax.tools.*;
import java.util.*;
import java.io.*;
import java.net.*;
import java.util.zip.*;
class Build {
 public static void main(String[] args)throws Exception{
  var c=ToolProvider.getSystemJavaCompiler();
  var files=new TreeMap<String,ByteArrayOutputStream>();
  var base=c.getStandardFileManager(null,null,null);
  var fm=new ForwardingJavaFileManager<StandardJavaFileManager>(base){
   public JavaFileObject getJavaFileForOutput(Location loc,String name,JavaFileObject.Kind kind,FileObject s){
    String p=name.replace('.','/')+".class";
    return new SimpleJavaFileObject(URI.create("mem:///"+p),kind){
     public OutputStream openOutputStream(){var b=new ByteArrayOutputStream();files.put(p,b);return b;}
    };
   }
  };
  var options=List.of("-proc:none","-encoding","UTF-8","-classpath",args[0]);
  if(!c.getTask(null,fm,null,options,null,base.getJavaFileObjects(Arrays.copyOfRange(args,1,args.length))).call())System.exit(1);
  var bytes=new ByteArrayOutputStream();
  try(var z=new ZipOutputStream(bytes)){for(var e:files.entrySet()){z.putNextEntry(new ZipEntry(e.getKey()));e.getValue().writeTo(z);z.closeEntry();}}
  System.out.println(Base64.getEncoder().encodeToString(bytes.toByteArray()));
 }
}

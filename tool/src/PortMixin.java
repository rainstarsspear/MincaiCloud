package mincailink.mixin;
import io.netty.channel.Channel;
import mincailink.SharedPort;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
@Mixin(targets="net.minecraft.server.network.ServerConnectionListener$1",remap=false)
abstract class PortMixin {
    @Inject(method="initChannel(Lio/netty/channel/Channel;)V",at=@At("RETURN"),remap=false)
    private void mincailink$attach(Channel ch,CallbackInfo info){SharedPort.install(ch);}
}

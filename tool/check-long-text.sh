docker exec -i -u 1000:1000 -w /opt/whale-girl mincai-lite-whale-girl-1 python3 -B - <<'MC_TEXT_CHECK'
import json, time, ctypes as C
from pathlib import Path
from collections import Counter
from bridge_linux import db
from bridge_linux.paths import runtime_home
from bridge_linux.messages import friendly_message_text

def load(file):
    return json.loads(Path(file).read_bytes())

def run():
    status = load('/exchange/status')
    session = load('/exchange/session')
    room = status.get('room') or ''
    if not (status.get('ready') and status.get('run') == session.get('run')
            and session.get('reverse') and room.endswith('@chatroom')
            and 0 <= time.time()-status['time']/1000 < 30):
        raise SystemExit('请在双向互通在线时检测，未读取消息')
    base = runtime_home()/'wechat-linux/db'
    caches = [p for p in base.glob('*') if not p.is_symlink() and (p/'message').is_dir()]
    print('缓存目录数',len(caches))
    if len(caches)!=1:
        raise SystemExit('无法唯一定位当前账号缓存，已停止')
    try:
        lib = C.CDLL('libzstd.so.1')
        unpack = lib.ZSTD_decompress
        unpack.argtypes = [C.c_void_p,C.c_size_t,C.c_char_p,C.c_size_t]
        unpack.restype = C.c_size_t
    except (OSError,AttributeError):
        unpack = None
    print('Zstd 支持',bool(unpack))
    original = db._friendly_text
    count = Counter()
    lengths = []
    def decode(x,kind):
        plain = original(x,kind)
        if kind!='文本' or plain!='[文本]':
            return plain
        if not isinstance(x,bytes) or not x:
            count['空值或已有占位符']+=1
            return plain
        if not x.startswith(bytes.fromhex('28b52ffd')):
            count['其他二进制']+=1
            return plain
        count['Zstd']+=1
        if not unpack or len(x)>131072:
            return plain
        out = C.create_string_buffer(131072)
        size = unpack(out,len(out),x,len(x))
        if not 0<size<=len(out):
            return plain
        try:
            body = out.raw[:size].decode('utf-8')
        except UnicodeDecodeError:
            return plain
        if '\x00' in body or not body.strip():
            return plain
        shown = friendly_message_text(dict(type='文本',content=body))
        lengths.append(len(shown.encode('utf-16-le'))//2)
        return plain
    db._friendly_text = decode
    try:
        rows = db.read_messages(caches[0],room,limit=100,strict=True)
    finally:
        db._friendly_text = original
    texts = [friendly_message_text(m) for m in rows if m['type']=='文本']
    print('最近文本数',len(texts),'占位符数',texts.count('[文本]'))
    print('解析异常字段统计',dict(count))
    print('试解码成功',len(lengths),'超过220',sum(n>220 for n in lengths),'最大长度',max(lengths,default=0))
    print('原有明文超过220',sum(len(s.encode('utf-16-le'))>440 for s in texts))
    print('已结束，无正文输出，未发送消息')
try:
    run()
except Exception as exc:
    print('检测中止',type(exc).__name__)
MC_TEXT_CHECK

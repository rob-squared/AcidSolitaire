import os, sys, json, subprocess, importlib.machinery, importlib.util
phase=sys.argv[1]; sys.argv=["acidsolitaire"]
path=os.environ["SNAP"]+"/usr/lib/acidsolitaire/acidsolitaire"
if not os.path.exists(path): path="/home/claude/acidsolitaire/linux/acidsolitaire"
sys.dont_write_bytecode=True
l=importlib.machinery.SourceFileLoader("acid",path); m=importlib.util.module_from_spec(importlib.util.spec_from_loader("acid",l)); l.exec_module(m)
from gi.repository import GLib
os.makedirs(m.DATA_DIR,exist_ok=True)
print("DATA",m.DATA_DIR,"SNAP",os.environ["SNAP"],flush=True)
_new=m.Gtk.FileChooserNative.new
class FC:
    @staticmethod
    def new(t,*a):
        d=_new(t,*a)
        if 'Folder' in t: d.set_current_folder(os.environ['PICS'])
        return d
class G:
    FileChooserNative=FC
    def __getattr__(s,n): return getattr(_G,n)
_G=m.Gtk; m.Gtk=G()
app=m.App()
JS1="""(async()=>{const r={};
r.mark=localStorage.getItem('probe'); localStorage.setItem('probe','kept');
const db=await new Promise((o,f)=>{const q=indexedDB.open('probe',1);q.onupgradeneeded=()=>q.result.createObjectStore('s');q.onsuccess=()=>o(q.result);q.onerror=()=>f(q.error)});
const g=(mode,fn)=>new Promise((o,f)=>{const t=db.transaction('s',mode);const q=fn(t.objectStore('s'));q.onsuccess=()=>o(q.result);q.onerror=()=>f(q.error)});
r.idb=await g('readonly',s=>s.get('k'))||null; await g('readwrite',s=>s.put('kept','k'));
r.sound=await new Promise(o=>{const a=new Audio('snd/tapplinktrimmed.ogg');a.onended=()=>o('played');a.onerror=()=>o('error '+(a.error&&a.error.message));document.addEventListener('pointerdown',()=>a.play().catch(e=>o('rej '+e)),{once:true,capture:true});setTimeout(()=>o('timeout t='+a.currentTime),8000)});
r.unlock=!!window.Sound;document.title='R1 '+JSON.stringify(r);})().catch(e=>document.title='R1 ERR '+e)"""
JS2="Backup.download(Backup.make(), 'probe-backup.xml')"
JS3="""(()=>{const i=document.createElement('input');i.type='file';i.multiple=true;i.webkitdirectory=true;document.body.appendChild(i);
i.onchange=async()=>{const s=[];for(const f of i.files){const b=await createImageBitmap(f).then(b=>b.width,e=>'bad '+e);s.push(f.name+':'+f.size+':'+b)}document.title='R3 '+window.ACID_PICKED_FOLDER+' '+s.join(',')};
i.oncancel=()=>{document.title='R3 cancel'};i.click();})()"""
def later(s,f): GLib.timeout_add_seconds(s,lambda:(f(),False)[1])
def go():
    v=app.window.view
    v.connect("notify::title",lambda *a:print("TITLE",v.get_title(),flush=True))
    v.get_settings().set_enable_write_console_messages_to_stdout(True)
    app.window._run_js(JS1)
    if phase=="1":
        later(14,lambda:(print("SAVE",flush=True),app.window._run_js(JS2)))
        later(40,lambda:(print("FOLDER",flush=True),app.window._run_js(JS3)))
        later(70,app.quit)
    else: later(14,app.quit)
later(6,go)
app.run(["acidsolitaire"])

import asyncio, json, logging, os, secrets, shutil, tempfile
from pathlib import Path
from fastapi import FastAPI, File, Form, Header, HTTPException, UploadFile, WebSocket, WebSocketDisconnect
from fastapi.responses import PlainTextResponse
from wyoming.server import AsyncServer
from wyoming.event import async_read_event, async_write_event
from wyoming.audio import AudioStart, AudioChunk, AudioStop
from wyoming.asr import Transcribe, Transcript

logging.basicConfig(level=os.getenv("LOG_LEVEL","INFO"))
log=logging.getLogger("cohear-service")
app=FastAPI(title="cohear transcription gateway", version="1.0.0")
SEM=asyncio.Semaphore(int(os.getenv("MAX_CONCURRENT","1")))

def auth(token):
    expected=os.getenv("API_TOKEN","")
    if expected and not token:
        raise HTTPException(401,"Missing API token")
    if expected and not secrets.compare_digest(token.removeprefix("Bearer ").strip(), expected):
        raise HTTPException(403,"Invalid API token")

def ffmpeg_filter(profile):
    return {"none":None,"voice":"highpass=f=80,lowpass=f=8000,afftdn=nf=-25","light":"highpass=f=60,afftdn=nf=-30","aggressive":"highpass=f=100,lowpass=f=7500,afftdn=nf=-20"}.get(profile)

async def normalize(src:Path,dst:Path,profile:str):
    cmd=["ffmpeg","-nostdin","-hide_banner","-loglevel","error","-y","-i",str(src),"-vn","-ac","1","-ar","16000"]
    flt=ffmpeg_filter(profile)
    if profile not in ("none","voice","light","aggressive"):
        raise HTTPException(400,"Unknown filter profile")
    if flt: cmd += ["-af",flt]
    cmd += ["-c:a","pcm_s16le",str(dst)]
    p=await asyncio.create_subprocess_exec(*cmd,stderr=asyncio.subprocess.PIPE)
    _,err=await p.communicate()
    if p.returncode: raise HTTPException(422,"Audio decoding failed: "+err.decode(errors="replace")[-1000:])

async def transcribe_wav(wav:Path, language=None, clean=None):
    cmd=[os.getenv("COHEAR_BINARY","/opt/cohear/cohear"),"--model",os.getenv("COHEAR_MODEL","/models/cohere-transcribe-2.0-nano")]
    lang=language or os.getenv("COHEAR_LANGUAGE","")
    if lang and lang != "auto": cmd += ["--language",lang]
    if (clean if clean is not None else os.getenv("COHEAR_CLEAN","true").lower()=="true"): cmd += ["--clean"]
    if os.getenv("COHEAR_CUDA","false").lower()=="true": cmd += ["--cuda"]
    if os.getenv("COHEAR_INT8","false").lower()=="true": cmd += ["--int8"]
    threads=os.getenv("COHEAR_THREADS","")
    if threads: cmd += ["--threads",threads]
    extra=os.getenv("COHEAR_EXTRA_ARGS","").split()
    cmd += extra+[str(wav)]
    async with SEM:
        p=await asyncio.create_subprocess_exec(*cmd,stdout=asyncio.subprocess.PIPE,stderr=asyncio.subprocess.PIPE)
        try: out,err=await asyncio.wait_for(p.communicate(),float(os.getenv("REQUEST_TIMEOUT_SECONDS","900")))
        except asyncio.TimeoutError:
            p.kill(); await p.wait(); raise HTTPException(504,"Transcription timed out")
    if p.returncode: raise HTTPException(500,"cohear failed: "+err.decode(errors="replace")[-2000:])
    return out.decode(errors="replace").strip()

async def process_file(src:Path, language=None, clean=None, profile=None):
    with tempfile.TemporaryDirectory(dir="/tmp/cohear") as td:
        wav=Path(td)/"audio.wav"
        await normalize(src,wav,profile or os.getenv("AUDIO_FILTER","none"))
        return await transcribe_wav(wav,language,clean)

@app.get("/health")
async def health():
    return {"status":"ok","binary":Path(os.getenv("COHEAR_BINARY","/opt/cohear/cohear")).exists(),"model":Path(os.getenv("COHEAR_MODEL","")).exists()}

@app.post("/v1/audio/transcriptions")
async def transcription(file:UploadFile=File(...), language:str|None=Form(None), response_format:str=Form("json"), filter_profile:str|None=Form(None), clean:bool|None=Form(None), authorization:str|None=Header(None)):
    auth(authorization)
    limit=int(os.getenv("MAX_UPLOAD_MB","250"))*1024*1024
    with tempfile.NamedTemporaryFile(dir="/tmp/cohear",delete=False,suffix=Path(file.filename or "audio").suffix) as f:
        total=0
        while chunk:=await file.read(1024*1024):
            total+=len(chunk)
            if total>limit: f.close(); Path(f.name).unlink(missing_ok=True); raise HTTPException(413,"Upload too large")
            f.write(chunk)
        src=Path(f.name)
    try: text=await process_file(src,language,clean,filter_profile)
    finally: src.unlink(missing_ok=True)
    if response_format=="text": return PlainTextResponse(text)
    return {"text":text}

@app.websocket("/v1/audio/stream")
async def stream(ws:WebSocket):
    token=ws.query_params.get("token","")
    if os.getenv("API_TOKEN","") and not secrets.compare_digest(token,os.getenv("API_TOKEN")): await ws.close(code=1008); return
    await ws.accept()
    suffix=ws.query_params.get("format","webm")
    with tempfile.NamedTemporaryFile(dir="/tmp/cohear",delete=False,suffix="."+suffix) as f: src=Path(f.name)
    try:
        with src.open("ab") as out:
            while True:
                msg=await ws.receive()
                if msg.get("bytes") is not None: out.write(msg["bytes"])
                elif msg.get("text") == "stop": break
        text=await process_file(src,ws.query_params.get("language"),None,ws.query_params.get("filter"))
        await ws.send_json({"text":text,"final":True})
    except WebSocketDisconnect: pass
    finally: src.unlink(missing_ok=True)

class WyomingHandler:
    async def handle_event(self,event): pass

async def handle_wyoming(reader,writer):
    audio=bytearray(); rate=16000; width=2; channels=1; language=None
    try:
        while event:=await async_read_event(reader):
            if Transcribe.is_type(event.type): language=Transcribe.from_event(event).language
            elif AudioStart.is_type(event.type):
                s=AudioStart.from_event(event); rate=s.rate; width=s.width; channels=s.channels
            elif AudioChunk.is_type(event.type): audio.extend(AudioChunk.from_event(event).audio)
            elif AudioStop.is_type(event.type):
                with tempfile.NamedTemporaryFile(dir="/tmp/cohear",delete=False,suffix=".raw") as f: f.write(audio); raw=Path(f.name)
                with tempfile.TemporaryDirectory(dir="/tmp/cohear") as td:
                    wav=Path(td)/"audio.wav"
                    cmd=["ffmpeg","-f",f"s{width*8}le","-ar",str(rate),"-ac",str(channels),"-i",str(raw),"-ac","1","-ar","16000","-y",str(wav)]
                    p=await asyncio.create_subprocess_exec(*cmd,stdout=asyncio.subprocess.DEVNULL,stderr=asyncio.subprocess.DEVNULL); await p.wait()
                    text=await transcribe_wav(wav,language)
                raw.unlink(missing_ok=True); await async_write_event(Transcript(text=text).event(),writer); audio.clear()
    except Exception as e: log.exception("Wyoming connection failed")
    finally: writer.close(); await writer.wait_closed()

@app.on_event("startup")
async def startup():
    server=await asyncio.start_server(handle_wyoming,"0.0.0.0",10300)
    app.state.wyoming=server

@app.on_event("shutdown")
async def shutdown(): app.state.wyoming.close(); await app.state.wyoming.wait_closed()

if __name__=="__main__":
    import uvicorn
    uvicorn.run("app.main:app",host="0.0.0.0",port=8080,log_level=os.getenv("LOG_LEVEL","info").lower())

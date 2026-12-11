import os, subprocess, tempfile, pathlib
from fastapi import FastAPI, UploadFile, File, Form, HTTPException
app=FastAPI(title='cohear wrapper')
def model_dir(): return f"/opt/cohear/models/cohere-transcribe-2.0{'-nano' if os.getenv('MODEL_SIZE','nano')=='nano' else ''}"
@app.get('/health')
def health(): return {'status':'ok','backend':'cohear','model':os.getenv('MODEL_SIZE','nano'),'accuracy':os.getenv('ACCURACY','balanced'),'device':os.getenv('DEVICE','cpu')}
@app.post('/v1/audio/transcriptions')
async def transcribe(file:UploadFile=File(...),language:str|None=Form(None)):
    acc=os.getenv('ACCURACY','balanced'); dev=os.getenv('DEVICE','cpu'); lang=language or os.getenv('LANGUAGE','')
    with tempfile.TemporaryDirectory() as td:
        src=pathlib.Path(td)/(file.filename or 'audio.wav'); src.write_bytes(await file.read())
        cmd=['cohear','--model',model_dir(),'--threads',os.getenv('CPU_THREADS','8')]
        if lang: cmd += ['--language',lang]
        if acc=='fast': cmd += ['--int8']
        elif acc not in ('balanced','maximum'): raise HTTPException(500,'ACCURACY muss maximum, balanced oder fast sein')
        if dev=='cuda': cmd += ['--cuda']
        cmd += [str(src)]
        p=subprocess.run(cmd,text=True,capture_output=True)
        if p.returncode: raise HTTPException(500,p.stderr[-4000:])
        return {'text':p.stdout.strip(),'model':os.getenv('MODEL_SIZE','nano'),'accuracy':acc,'language':lang or 'auto'}

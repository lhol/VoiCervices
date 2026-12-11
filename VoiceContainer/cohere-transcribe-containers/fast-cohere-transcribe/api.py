import os, subprocess, tempfile, pathlib
from fastapi import FastAPI, UploadFile, File, Form, HTTPException
app=FastAPI(title="fast-cohere-transcribe wrapper")
@app.get('/health')
def health(): return {'status':'ok','backend':'fast-cohere-transcribe','model':os.getenv('MODEL_SIZE','nano'),'accuracy':os.getenv('ACCURACY','balanced')}
@app.post('/v1/audio/transcriptions')
async def transcribe(file: UploadFile=File(...), language: str|None=Form(None)):
    model=os.getenv('MODEL_SIZE','nano'); accuracy=os.getenv('ACCURACY','balanced'); lang=language or os.getenv('LANGUAGE','de')
    with tempfile.TemporaryDirectory() as td:
        src=pathlib.Path(td)/pathlib.Path(file.filename or 'audio.wav').name; src.write_bytes(await file.read())
        out=pathlib.Path(td)/'result'
        if model=='2b':
            cmd=['./transcribe_2b',str(src),str(out),'-l',lang,'--json','--force']
            if accuracy=='maximum': cmd += ['--profile','baseline']
            elif accuracy=='fast': cmd += ['--profile','fast']
            else: cmd += ['--profile','tuned']
        else:
            candidates=['./nano/transcribe_nano','./nano/transcribe','./transcribe_nano']
            exe=next((x for x in candidates if pathlib.Path(x).exists()),None)
            if not exe: raise HTTPException(500,'Nano-Runner im gewählten Upstream-Stand nicht gefunden')
            cmd=[exe,str(src),str(out),'-l',lang,'--json','--force']
        p=subprocess.run(cmd,text=True,capture_output=True)
        if p.returncode: raise HTTPException(500,p.stderr[-4000:])
        txt=out.with_suffix('.txt')
        return {'text':txt.read_text().strip() if txt.exists() else p.stdout.strip(),'model':model,'accuracy':accuracy,'language':lang}

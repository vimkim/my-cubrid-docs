# Transcription MODEL (not production code) of heap_attrinfo_determine_disk_layout decision logic,
# base (e228a2a9d0) vs head (00bdddbcac). Evidence level 3 (model of source), not an execution of the C code.
import itertools, sys
STUB = 28  # any value; only relation size > STUB matters. Use the real constant relation, tested for several.
def run(cols, preplan, keep_form, target, mvcc_extra, hdr, stub, head):
    # cols: list of (is_fixed, storage, is_null, size) ; storage in DEF,PREF,FOUT,FIN
    # preplan: list of (selected, reused) or None (empty plan)
    plan = [list(p) for p in preplan] if preplan is not None else None
    payload = 0; has_oos = False
    colsize = [None]*len(cols)
    for i,(fx,st,nl,sz) in enumerate(cols):
        if fx:
            payload += sz
            if not head: colsize[i]=sz
        elif plan is not None and plan[i][1]:
            payload += stub; has_oos = True
            if not head: colsize[i]=stub
        else:
            cs = 0 if nl else sz
            if not head: colsize[i]=cs
            if keep_form:
                # keep_column_form: model: some columns in old record are OOS stubs -> reused (keep_form[i])
                if keep_form[i]:
                    if plan is None: plan=[[False,False] for _ in cols]
                    plan[i][0]=True; plan[i][1]=True
                if plan is not None and plan[i][1]:
                    payload += stub; has_oos=True
                else: payload += cs
            elif st=='FOUT' and not nl and cs>stub:
                if plan is None: plan=[[False,False] for _ in cols]
                plan[i][0]=True; payload += stub; has_oos=True
            else: payload += cs
    cand=[]
    if (not keep_form) and hdr+payload+mvcc_extra>target:
        for i,(fx,st,nl,sz) in enumerate(cols):
            if head:
                if (plan is None or (not plan[i][0] and not plan[i][1])) and not fx and st!='FIN':
                    cs = 0 if nl else sz   # second pr_data_writeval_disk_size (idempotent)
                    if cs>stub: cand.append((st=='PREF', cs, i))
            else:
                if (plan is None or not plan[i][0]) and not fx and st!='FIN' and colsize[i]>stub:
                    cand.append((st=='PREF', colsize[i], i))
    return payload, has_oos, sorted(cand), [tuple(p) for p in plan] if plan else None

import random
random.seed(1)
bad=0; n=0
sizes=[0,1,stub:=28,29,30,100,5000] if False else [0,1,27,28,29,100,5000]
for stub in (28,32):
  for trial in range(200000):
    k=random.randint(1,12)
    cols=[]
    for _ in range(k):
        fx=random.random()<0.3
        st=random.choice(['DEF','PREF','FOUT','FIN'])
        nl=random.random()<0.15
        sz=random.choice(sizes)
        cols.append((fx,st,nl,sz))
    mode=random.choice(['none','pre','keep'])
    preplan=None; keep=None
    if mode=='pre':
        preplan=[]
        for (fx,st,nl,sz) in cols:
            reused = (not fx) and random.random()<0.3
            preplan.append((reused,reused))   # plan_reused_oos_stubs sets selected=reused=true together
    elif mode=='keep':
        keep=[(not c[0]) and random.random()<0.3 for c in cols]
    target=random.choice([10,50,100,200,4060]); hdr=random.choice([8,16]); mv=random.choice([0,16])
    a=run(cols,preplan,keep,target,mv,hdr,stub,False); b=run(cols,preplan,keep,target,mv,hdr,stub,True)
    n+=1
    if a!=b:
        bad+=1
        if bad<5: print("DIFF",cols,mode,a,b)
print("trials",n,"mismatches",bad)

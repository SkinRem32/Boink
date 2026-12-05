"""BOINK! economie: 90 dagen voor drie soorten spelers, gratis en PRO.
Gebruik: python3 econ4.py  (getallen bovenaan aanpassen)"""
import sys, json
# ---------- instellingen (dit is wat we afstemmen) ----------
C=dict(
  SKINS=[300,600,1000,1800,3000,5000,12000,25000],
  UPG_BASIS=(400,450,450,700), UP_GROEI=2.2,
  PAS=6000, PAS_GRATIS=lambda n:40+n*18, PAS_PRO=lambda n: 0 if n in(10,20) else (400+n*30 if n%5==0 else 60+n*20),
  DAG=[30,50,75,100,150,200,400],
  MISSIE=[40,80,150], PRO_MISSIE=0,
  HOOGTE_DEEL=20,        # hoogtebonus = meters / dit
  WEEKEND=2.0,
  RAD=84, KIST=217.5,
  WEEK=500,
  BEKERS=[50,100,250,500,400,500,350,600,300,300,600,1500],   # beloning per beker
  BEKER_DAG=None,        # wanneer gehaald (wordt hieronder geschat)
  LVL_EXTRA={5:300,10:500,15:800,20:1000,30:1500,40:2000,50:3000,75:5000},
  LVL_GEWOON=lambda L:min(250,30+5*L),
)
xpL=lambda L:0 if L<=1 else round(150*(L-1)+25*(L-1)**2)
# gemeten per potje: munten opgepakt (zonder hoogtebonus), meters, level-XP, pas-XP
SPELERS={
 'licht':   dict(potjes=3, opgepakt=60, meter=580, lxp=71, pxp=27, missies=1.0, dagbel=.7, week=False, bekerTempo=.5),
 'gewoon':  dict(potjes=8, opgepakt=70, meter=760, lxp=90, pxp=35, missies=2.5, dagbel=1,  week=True,  bekerTempo=1),
 'fanatiek':dict(potjes=20,opgepakt=90, meter=940, lxp=109,pxp=43, missies=3.0, dagbel=1,  week=True,  bekerTempo=1.6)}

def upg_prijzen(c):
  return sorted(int(b*f) for b in c['UPG_BASIS'] for f in (1,c['UP_GROEI'],c['UP_GROEI']**2))

def speel(naam,s,c,pro=False,koopPas=True,dagen=90):
  geld=0;lxp=0;pxp=0;L=1;tred=0;maandStart=1
  skins={};upg=upg_prijzen(c);upgOp=0;pasDag=[];bron={}
  def plus(k,v):
    nonlocal geld;geld+=v;bron[k]=bron.get(k,0)+v
  beker_tijd=sorted(range(len(c['BEKERS'])))  # beker i gehaald rond dag (i+1)*3/tempo
  for d in range(1,dagen+1):
    if (d-1)%30==0: tred=0;pxp=0;maandStart=d;pasOpen=pro   # nieuwe maand, nieuwe pas
    wk=(d%7) in (6,0)
    per=s['opgepakt']*(c['WEEKEND'] if wk else 1)+s['meter']/c['HOOGTE_DEEL']
    plus('potjes',s['potjes']*per)
    m=s['missies']; mg=sum(c['MISSIE'][:int(m)])+(m-int(m))*(c['MISSIE'][int(m)] if int(m)<3 else 0)
    plus('missies',mg)
    if pro and c['PRO_MISSIE']: plus('pro-missie',c['PRO_MISSIE']*(.5 if naam=='licht' else .85))
    plus('dagbeloning',c['DAG'][(d-1)%7]*s['dagbel'])
    plus('rad',c['RAD']*(2 if pro else 1))
    if pro: plus('pro-kist',c['KIST'])
    if s['week'] and d%7==0: plus('week',c['WEEK'])
    for i,b in enumerate(c['BEKERS']):
      if round((i+1)*2.5/s['bekerTempo']*(1+i*.25))==d: plus('bekers',b)
    lxp+=s['potjes']*s['lxp']+m*40; pxp+=s['potjes']*s['pxp']+m*40+(60 if pro and c['PRO_MISSIE'] else 0)
    while xpL(L+1)<=lxp:
      L+=1;plus('levels',c['LVL_EXTRA'].get(L,c['LVL_GEWOON'](L)))
    while tred<20 and pxp>=(tred+1)*400:
      tred+=1;plus('pas gratis',c['PAS_GRATIS'](tred))
      if pasOpen: plus('pas rij',c['PAS_PRO'](tred))
    # uitgeven: pas (als hij wil en het kan, eerste week van de maand), dan goedkoopste van upgrades/poppetjes
    if koopPas and not pro and not pasOpen and d-maandStart<10 and geld>=c['PAS']:
      geld-=c['PAS'];pasOpen=True;pasDag.append(d)
      for t in range(1,tred+1): plus('pas rij',c['PAS_PRO'](t))
    while True:
      kandidaten=[('skin',p) for p in c['SKINS'] if p not in skins]+([('upg',upg[upgOp])] if upgOp<len(upg) else [])
      if not kandidaten: break
      soort,p=min(kandidaten,key=lambda x:x[1])
      if geld<p: break
      geld-=p
      if soort=='skin': skins[p]=d
      else: upgOp+=1
  alles=max(skins.values()) if len(skins)==len(c['SKINS']) else None
  return dict(L=L,skins=skins,alles=alles,upg=upgOp,over=round(geld),bron={k:round(v) for k,v in bron.items()},pas=pasDag,
              perdag=round(sum(bron.values())/dagen))

def rapport(c,titel):
  print('\n######',titel)
  for pro in (False,True):
    for n,s in SPELERS.items():
      r=speel(n,s,c,pro=pro)
      print(f"{'PRO ' if pro else 'gratis'} {n:9s} {r['perdag']:5d}/dag  alles op dag {str(r['alles']):>5s}  upgrades {r['upg']}/12  level {r['L']}  pas gekocht {r['pas']}  over {r['over']}")
  r=speel('gewoon',SPELERS['gewoon'],c)
  print('  gewoon, bronnen (90 dagen):',r['bron'])
  print('  gewoon, dag per poppetje:',r['skins'])

if __name__=='__main__':
  rapport(C,'NU')

"""Een maand BOINK! voor drie soorten spelers. Getallen komen uit het spel en de metingen."""
SKINS=[300,600,1000,1800,3000,5000,12000,25000]
UPG=[int(b*f) for b in (400,450,450,700) for f in (1,2.2,4.84)]
PAS=6000
DAG=[30,50,75,100,150,200,400]
RAD=84; RAD_XP=10
BEKERS=5450
xpL=lambda L:0 if L<=1 else round(150*(L-1)+25*(L-1)**2)
EXTRA={5:300,10:500,15:800,20:1000,30:1500,40:2000,50:3000,75:5000}
lvlBel=lambda L:EXTRA.get(L,min(250,30+5*L))
SPELERS={
 'licht':   dict(potjes=3, munt=89, lxp=71, pxp=27, missies=1, misgeld=40, dagen_dagbel=.7, raden=1, week=False),
 'gewoon':  dict(potjes=8, munt=115,lxp=90, pxp=35, missies=2.5,misgeld=215, dagen_dagbel=1,  raden=1, week=True),
 'fanatiek':dict(potjes=20,munt=140,lxp=109,pxp=43, missies=3, misgeld=270, dagen_dagbel=1,  raden=2, week=True)}
def maand(naam,s,koopPas=False):
  geld=0;lxp=0;pxp=0;L=1;tred=0;skins=[];upg=0;dagen_skins={};inkomsten={'potjes':0,'missies':0,'dagbeloning':0,'rad':0,'pas gratis':0,'levels':0,'bekers':0,'week':0}
  pasGekocht=None
  for d in range(1,31):
    weekend=(d%7) in (6,0)
    run=s['potjes']*s['munt']*(2 if weekend else 1); geld+=run; inkomsten['potjes']+=run
    geld+=s['misgeld']; inkomsten['missies']+=s['misgeld']
    db=DAG[(d-1)%7]*s['dagen_dagbel']; geld+=db; inkomsten['dagbeloning']+=db
    r=RAD*s['raden']; geld+=r; inkomsten['rad']+=r
    if s['week'] and d%7==0: geld+=500; inkomsten['week']+=500
    if d<=14: b=BEKERS/14*(0.5 if naam=='licht' else 1); geld+=b; inkomsten['bekers']+=b
    lxp+=s['potjes']*s['lxp']+s['missies']*40+RAD_XP*s['raden']
    pxp+=s['potjes']*s['pxp']+s['missies']*40+RAD_XP*s['raden']
    while xpL(L+1)<=lxp: L+=1; geld+=lvlBel(L); inkomsten['levels']+=lvlBel(L)
    while tred<20 and pxp>=(tred+1)*400: tred+=1; g=40+18*tred; geld+=g; inkomsten['pas gratis']+=g
    # uitgeven: eerst poppetjes (goedkoopste eerst), pas als je hem wilt
    if koopPas and pasGekocht is None and geld>=PAS: geld-=PAS; pasGekocht=d
    for p in SKINS:
      if p not in skins and geld>=p: geld-=p; skins.append(p); dagen_skins[p]=d
  return dict(level=L,pastrede=tred,skins=dagen_skins,over=round(geld),inkomsten={k:round(v) for k,v in inkomsten.items()},pas=pasGekocht)
for n,s in SPELERS.items():
  r=maand(n,s)
  tot=sum(r['inkomsten'].values())
  print(f"\n== {n}: {s['potjes']} potjes/dag ==  per dag gemiddeld {round(tot/30)} munten, na 30 dagen level {r['level']}, pastrede {r['pastrede']}")
  print('  bron per maand:',r['inkomsten'])
  print('  dag waarop poppetje gekocht:',{k:v for k,v in r['skins'].items()},' over:',r['over'])
  r2=maand(n,s,koopPas=True); print('  met pas kopen: pas op dag',r2['pas'],' poppetjes:',r2['skins'])

from importlib import import_module
import sys,os
sys.path.insert(0,os.path.dirname(__file__))
from munten_model_basis import *
import copy
c=copy.deepcopy(C)
c['SKINS']=[500,1000,2000,3500,6000,10000,22000,38000]
c['HOOGTE_DEEL']=25
c['PAS_PRO']=lambda n: 0 if n in(10,20) else (500 if n%5==0 else 40+n*10)
c['LVL_GEWOON']=lambda L:min(150,20+4*L)
c['LVL_EXTRA']={5:300,10:500,15:600,20:800,30:1200,40:1500,50:2000,75:3000,100:5000}
c['PRO_MISSIE']=300
c['BEKERS']=[50,100,80,80,50,100,200,250,300,300,400,350,400,300,600,300,700,800,700,800,400,1000,900,700,800,600,800,1500,1000,700]
rapport(c,'NIEUW')
import json
print('\nbekers totaal (gratis):',sum(c['BEKERS']),' sterren totaal voor de 8 koop-poppetjes:',sum(round(p*.25*k/10)*10 for p in c['SKINS'] for k in (1,2,3)))

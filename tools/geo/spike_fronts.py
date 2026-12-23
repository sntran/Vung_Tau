"""A trial for plan 0036: finds the walls of each building of the town that face a street.

Usage: python tools/geo/spike_fronts.py

A wall is a front when it is not behind a neighbor, a road is within 14 m, and
the wall faces it. A building with no such wall gets its best open wall. It
writes data/geo/build/town_fronts.json: the id of the building -> [[the number
of the wall, 1 for a named street or 0 for a hem]].
"""
import json,glob,math,random
import numpy as np
from shapely.geometry import Point,LineString
from shapely.strtree import STRtree
from shapely.ops import nearest_points
rs=json.load(open('data/geo/build/roads.json')); rs=rs.get('roads',rs)
R=[r for r in rs if len(r['points'])>1 and r['type'] not in('steps',)]
L=[LineString([(q[0],q[2]) for q in r['points']]) for r in R]; t=STRtree(L)
out={}; lots=0; shop=0; none=0; floors_total=0; lens=[]
for f in glob.glob('data/geo/build/town/*_*.json'):
    for b in json.load(open(f)).get('buildings',[]):
        r=b[6]; ring=list(zip(r[::2],r[1::2])); hid=b[7]; n=len(ring); H=b[2]-b[1]
        ed=[]
        for e in range(n):
            a=ring[e]; c=ring[(e+1)%n]; l=math.dist(a,c)
            if l<2.2: continue
            if e<len(hid) and hid[e]>b[1]+0.5*H: continue
            m=((a[0]+c[0])/2,(a[1]+c[1])/2); nx,nz=-(c[1]-a[1])/l,(c[0]-a[0])/l
            i=t.nearest(Point(m)); q=L[i].interpolate(L[i].project(Point(m))); dx,dz=q.x-m[0],q.y-m[1]; d=math.hypot(dx,dz)
            gap=d-R[i]['width']/2; dot=(dx*nx+dz*nz)/max(d,.01)
            ed.append((e,l,gap,dot,bool(R[i]['name']) and R[i]['type'] not in('alley','footway','path')))
        fr=[(e,s) for e,l,g,dot,s in ed if g<14 and dot>0.7]
        if not fr:
            c=[x for x in ed if x[3]>0]
            if c: 
                x=max(c,key=lambda x:x[3]-x[2]/60); fr=[(x[0],False)]
        if not fr: none+=1; continue
        out[b[0]]=[[e,1 if s else 0] for e,s in fr]
        for e,s in fr:
            l=next(x[1] for x in ed if x[0]==e); k=max(1,round(l/4.8)); lots+=k; shop+=k*s; floors_total+=k*max(1,round(H/3.4))
json.dump(out,open('data/geo/build/town_fronts.json','w'))
print('buildings with a front',len(out),'none',none,'lots',lots,'on named streets',shop,'floor modules',floors_total)

#!/usr/bin/env python3
"""Render build/world.csv (from tests/dump_world.luau) as a top-down PNG: python3 tools/render_world.py"""
import os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build"))
# Make the CSV first: luaurun tests/dump_world.luau . $(find src/shared src/server -name "*.luau") > build/world.csv
import sys, math
from PIL import Image, ImageDraw
S=2; N=1240*S
img=Image.new("RGB",(N,N)); px=img.load()
mat={"Grass":(150,210,160),"Sand":(240,220,170),"Rock":(170,160,190),"Slate":(130,120,160),"Mud":(150,120,140),"Snow":(240,240,255),"LeafyGrass":(120,200,150),"Pavement":(200,190,200),"Ground":(190,170,150),"Basalt":(90,80,110),"Salt":(230,230,240),"Glacier":(190,220,250),"Ice":(200,230,250),"Pebble":(190,180,200),"Limestone":(220,210,190),"Sandstone":(220,180,150),"CrackedLava":(200,90,120),"Asphalt":(80,80,90),"Cobblestone":(160,150,160),"Concrete":(180,180,180),"Brick":(180,110,100),"WoodPlanks":(180,140,100)}
def P(x,z): return ((x+620)*S,(z+620)*S)
parts=[]
for line in open("world.csv"):
    f=line.strip().split(",")
    if f[0]=="T":
        x,z,h=int(f[1]),int(f[2]),float(f[3]); c=mat.get(f[4],(255,0,255))
        k=max(0.35,min(1.4,0.85+h/120))
        if f[5]=="true": c=(90,150,230); k=1
        c=tuple(int(min(255,v*k)) for v in c)
        X,Z=P(x,z)
        for i in range(4*S):
            for j in range(4*S):
                if X+i<N and Z+j<N: px[X+i,Z+j]=c
    elif f[0]=="P":
        parts.append(f)
d=ImageDraw.Draw(img,"RGBA")
parts.sort(key=lambda f: float(f[2])+float(f[5])/2)
for f in parts:
    x,y,z,sx,sy,sz,rxx,rxz,lzx,lzz,r,g=map(float,f[1:13]); b=float(f[14]); t=float(f[15])
    if abs(y)>400: continue
    hx,hz=sx/2,sz/2
    pts=[]
    for a,c in((-1,-1),(1,-1),(1,1),(-1,1)):
        wx=x+rxx*hx*a-lzx*hz*c; wz=z+rxz*hx*a-lzz*hz*c
        pts.append(P(wx,wz))
    d.polygon(pts,fill=(int(r*255),int(g*255),int(b*255),int(255*(1-t)*0.85)),outline=(0,0,0,60))
img.save("world_top.png")
# hidden realms separately

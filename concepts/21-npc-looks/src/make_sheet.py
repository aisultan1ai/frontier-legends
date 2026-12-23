import os
from PIL import Image, ImageDraw, ImageFont
TR="/Users/aisultanaikyn/.claude/projects/-Users-aisultanaikyn-Desktop-frontier-legends/0f7e8e05-4727-4ab4-823e-08e345ff421b/tool-results/"
UP="/Users/aisultanaikyn/Desktop/frontier-legends/concepts/21-npc-looks/upload/"
rows=[("captain_aldric","Captain Aldric","bo7zc4"),("elder_maren","Elder Maren","r0xqdk"),("guildmaster_rhea","Guildmaster Rhea","mkddjd"),
("smith_borin","Smith Borin","kptkr9"),("merchant_lina","Merchant Lina","7mb8z7"),("innkeeper_tom","Innkeeper Tom","3r7fbm"),
("hunter_kael","Hunter Kael","5j11sf"),("miner_greta","Miner Greta","ewthep"),("trainer_sword","Bastian - Sword","f0h94j"),
("trainer_daggers","Nyx - Daggers","5hae1o"),("trainer_bow","Ilsa - Bow","4zkc1j"),("trainer_staff","Orrin - Staff","mpza6r")]
files=os.listdir(TR)
def find(s): return TR+[f for f in files if s in f][0]
TW,TH=600,480
try: F=ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf",30); f2=ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf",18)
except: F=f2=ImageFont.load_default()
cols=4
W=cols*TW+(cols+1)*16; H=90+3*(TH+16)+16
sheet=Image.new("RGB",(W,H),(24,22,20)); d=ImageDraw.Draw(sheet)
d.text((20,20),"FRONTIER: LEGENDS: custom NPC Shirt/Pants (Studio R6 preview: back | front)",font=F,fill=(235,215,160))
d.text((20,58),"24 templates 585x559 in concepts/21-npc-looks/upload. Thumbnails: shirt, pants",font=f2,fill=(180,170,150))
for i,(nid,label,key) in enumerate(rows):
    im=Image.open(find(key)).convert("RGB")
    crop=im.crop((560,190,1310,740)).resize((TW,int(550*TW/750)))
    x=16+(i%cols)*(TW+16); y=90+(i//cols)*(TH+16)
    tile=Image.new("RGB",(TW,TH),(40,36,32)); tile.paste(crop,(0,40))
    # thumbs
    for j,k in enumerate(("shirt","pants")):
        t=Image.open(UP+f"{nid}_{k}.png").convert("RGBA").resize((117,112))
        bg=Image.new("RGBA",t.size,(70,66,60,255)); bg.alpha_composite(t)
        tile.paste(bg.convert("RGB"),(TW-2*(117+6),TH-112-6) if j==0 else (TW-117-6,TH-112-6))
    td=ImageDraw.Draw(tile); td.rectangle((0,0,TW,40),fill=(30,28,26)); td.text((10,5),label,font=F,fill=(240,225,180))
    sheet.paste(tile,(x,y))
sheet.save("/Users/aisultanaikyn/Desktop/frontier-legends/concepts/21-npc-looks/custom-sheet.png")
print(sheet.size)

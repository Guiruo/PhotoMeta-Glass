from PIL import Image, ImageDraw, ImageFilter
S=1024
img=Image.new('RGB',(S,S))
px=img.load()
# diagonal gradient blue -> pink -> teal
stops=[(0.0,(64,140,255)),(0.55,(255,120,190)),(1.0,(64,210,200))]
for y in range(S):
    for x in range(S):
        t=(x+y)/(2*S)
        for i in range(len(stops)-1):
            if stops[i][0]<=t<=stops[i+1][0]:
                f=(t-stops[i][0])/(stops[i+1][0]-stops[i][0])
                c=tuple(int(stops[i][1][k]+(stops[i+1][1][k]-stops[i][1][k])*f) for k in range(3))
                break
        px[x,y]=c
overlay=Image.new('RGBA',(S,S),(0,0,0,0))
d=ImageDraw.Draw(overlay)
# glass card
d.rounded_rectangle([172,272,852,752],radius=120,fill=(255,255,255,70),outline=(255,255,255,200),width=6)
# camera bump
d.rounded_rectangle([372,212,652,300],radius=44,fill=(255,255,255,90),outline=(255,255,255,200),width=6)
# lens
d.ellipse([352,352,672,672],fill=(255,255,255,55),outline=(255,255,255,235),width=14)
d.ellipse([432,432,592,592],fill=(30,60,120,160))
d.ellipse([472,452,540,520],fill=(255,255,255,200))
# flash dot
d.ellipse([724,356,784,416],fill=(255,255,255,230))
img=Image.alpha_composite(img.convert('RGBA'),overlay).convert('RGB')
img.save('PhotoMeta/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png')
print('ok')

extends "res://ui/analysis_pages.gd"

const Flash = preload("res://training/flash_rules.gd")
var flash_back := "result"

func flash_setup():
	title("背闪训练","所有技能参数均为训练估算值    /    对闪光敏感时请勿使用")
	choice("volley",Flash.MODES,p.flash_mode,40,125,area.x-80,58)
	var half := area.x*0.50
	var tile := (half-106)/3
	box(Rect2(40,201,half-49,405),CARD)
	txt(66,234,"选择单项",21,FG,true)
	txt(206,234,"点选后切换到单项训练",16,DIM)
	for i in 9:
		var x := 62+(i%3)*(tile+10)
		var y := 263+floori(i/3.0)*68
		btn("device"+str(i),Rect2(x,y,tile,56),Flash.NAMES[i],false,p.flash_mode==0 and p.flash_type==i,18)
		draw_circle(Vector2(x+15,y+28),4,Flash.TYPES[i].tint)
	if p.flash_mode==0:
		var c: Dictionary = Flash.TYPES[p.flash_type]
		var s := Flash.timing(p.flash_type,p.flash_level,false)
		txt(66,500,Flash.INSTRUCTIONS[p.flash_type],20,BLUE,true,half-100)
		if p.flash_type==Flash.KITE:
			txt(66,535,"由模拟敌人控制引爆，可在飞行途中触发",16,DIM)
			btn("sk_kite",Rect2(62,550,(half-100)*0.48,45),"KITE 独立预览",false,false,16)
			if p.mode==7 and not ab.active:
				btn("sk_front",Rect2(70+(half-100)*0.48,550,(half-100)*0.48,45),"正面快速训练",false,false,16)
		else:
			txt(66,553,"预计触发 %.2f 秒    /    基础恢复 %.2f 秒"%[s.y,c.blind],17,DIM)
	else:
		txt(66,500,["","随机九种来袭，单靶练习","双靶连续射击，随机来袭","每组三次连续来袭，间隔用于组间"][p.flash_mode],19,BLUE,true,half-100)
		txt(66,553,"射击可摧毁巡游鳐与凝视，暮潮无法靠转身躲避",17,DIM,false,half-95)
	box(Rect2(half+9,201,half-49,405),CARD)
	var left := half+32
	var w := half-103
	txt(left,249,"难度",19,FG,true)
	choice("level",["入门","标准","进阶"],p.flash_level,left+148,221,w-148)
	stepper("flash_gap",left,282,w)
	stepper("flash_light",left,354,w)
	txt(left,462,"低亮度保护",19,FG,true)
	choice("dim",["关闭","开启"],int(p.flash_dim),left+179,434,w-179)
	txt(left,541,"声音提示",19,FG,true)
	choice("cue",["关闭","开启"],int(p.flash_audio),left+179,513,w-179)
	txt(42,653,"低亮度保护将亮幕限制在 20% 以内。亮度不改变判定。",18,DIM)
	btn("sk_lab",Rect2(area.x-695,626,170,63),"技能实验室")
	btn("sk_packs",Rect2(area.x-515,626,170,63),"资源包")
	btn("setup",Rect2(area.x-335,626,295,63),"返回训练设置    →",true)

func flash_results():
	var all: Dictionary = row.flash_stats
	var cfg: Dictionary = row.settings
	title("背闪分项",Flash.MODES[cfg.flash_mode]+"   /   "+["入门","标准","进阶"][cfg.flash_level]+"    /    单位为毫秒和度")
	var names := ["训练对象","成功 / 次数","成功率","反应","转身角","回正误差","回正后首中","射击命中率"]
	var step := (area.x-80)/names.size()
	for j in names.size():
		center(Rect2(40+j*step,121,step,40),names[j],16,DIM)
	for i in range(-1,9):
		var data: Dictionary = all if i<0 else all.types.get(i,{})
		var y := 168+(i+1)*44
		box(Rect2(40,y,area.x-80,41),Color("193340") if i<0 else (CARD if i%2==0 else SOFT),5)
		center(Rect2(40,y,step,41),"全部" if i<0 else Flash.NAMES[i],17,BLUE if i<0 else Flash.TYPES[i].tint)
		for j in range(1,names.size()):
			var v := "—"
			if data:
				if j==1:
					v = "%d / %d"%[data.avoided,data.attempts]
				elif j==2:
					if data.attempts:
						v = "%.1f%%"%data.success
				else:
					var key: String = ["reaction","turn","error","post","accuracy"][j-3]
					if data[key]>=0:
						v = ("%.0f" if j in [3,6] else "%.1f%%" if j==7 else "%.1f°")%data[key]
			center(Rect2(40+j*step,y,step,41),v,17,FG if data else DIM)
	txt(44,635,"回正误差取触发后 0.6 秒与初始朝向的夹角。回到初始朝向 10° 内后开始计算首中耗时。",16,DIM)
	txt(44,671,"横线表示暂无有效样本。分项射击按最近一次来袭归属，不含成功击毁装置的射击。",16,DIM)

extends Node
## A personal chest: item moves and the stash are persisted in the same save transaction.
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Save := preload("res://scripts/sim/save_game.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const Coop := preload("res://scripts/net/coop.gd")
const ChestScene := preload("res://loma_v13/chest/Chest.tscn")
const KEY := "loma_store"
const MODE := "loma_chest"
const CAPACITY := 8
const MAX_STACK := 999
const AT := Vector3(3.20,.281,-1.60)
var w
var game
var chest: Node3D
var opened := false
var panel: PanelContainer
var list_pack: VBoxContainer
var list_chest: VBoxContainer
var banner: Label
var msg: Label

func setup(world, main, house: Node3D) -> void:
 w=world;game=main
 chest=ChestScene.instantiate() as Node3D
 house.add_child(chest)
 chest.position=AT
 chest.rotation.y=-PI*.5
 var entries := _state()
 if not w.has_meta(KEY):w.set_meta(KEY,entries)
 _build_panel()
 _refresh_model()
 set_process(true)

func _state() -> Dictionary:
 if w == null:return {}
 var raw = w.get_meta(KEY,{})
 var out: Dictionary={}
 if not raw is Dictionary:return out
 for k in raw:
  if out.size()>=CAPACITY:break
  if not Ref.t("ITEMS").has(String(k)):continue
  var v = raw[k]
  if not (v is int or (v is float and is_finite(v))): continue
  var n:=clampi(int(v),0,MAX_STACK)
  if n>0:out[String(k)]=n
 return out

func _local_allowed() -> bool:
 return w != null and w.P != null and Coop.auth(w) and not w.has_meta("world_from_host")

func _near() -> bool:
 if w==null or chest==null or not is_instance_valid(chest) or w.P==null or not w.playing:return false
 var p = w.P
 if p.dead>0 or p.mount!=null or p.fly or p.swim or String(p.get("cap")) in ["ko","drag"] or bool(w.bm.get("on",false)):return false
 var offset:Vector3=p.pos-chest.global_position
 var flat:=Vector3(offset.x,0,offset.z)
 return absf(offset.y)<.82 and flat.length()<1.52 and flat.dot(chest.global_transform.basis.z)>.15

func prompt() -> String:
 if opened or not _near() or w.ui_open:return ""
 return "[E] Abrir cofre de la Loma" if _local_allowed() else "Cofre personal · disponible en partida local o de anfitrión"

func handle_input(e:InputEvent) -> bool:
 if not (e is InputEventKey) or not e.pressed:return false
 var k:int=e.physical_keycode if e.physical_keycode!=0 else e.keycode
 if opened:
  if not e.echo and (k==KEY_E or k==KEY_ESCAPE):
   close_chest()
  return true
 if k==KEY_E and not e.echo and _local_allowed() and _near() and not w.ui_open:
  return open_chest()
 return false

func open_chest() -> bool:
 if opened or not _local_allowed() or not _near() or w.ui_open:return false
 opened=true
 w.ui_open=true
 w.set_meta("ui",MODE)
 chest.call("set_open",true)
 panel.show()
 msg.text="La tapa permanece abierta mientras guardas o recoges objetos."
 _refresh()
 return true

func close_chest() -> void:
 if not opened:return
 opened=false
 if is_instance_valid(chest):chest.call("set_open",false)
 if is_instance_valid(panel):panel.hide()
 if w!=null and w.get_meta("ui","")==MODE:
  w.set_meta("ui","")
  w.ui_open=false

func _process(_dt:float) -> void:
 if opened and (not _near() or w.get_meta("ui","")!=MODE or not _local_allowed()):
  close_chest()

## No phantom items: adding and taking are reversible if saving fails. Single counts can be moved
## with the normal buttons; larger amounts can be moved with the labelled stack buttons.
func transfer(id:String, amount:int, deposit:bool) -> bool:
 if not opened or not _local_allowed() or not _near() or w.get_meta("ui","")!=MODE:return false
 if not Ref.t("ITEMS").has(id) or amount<1 or amount>MAX_STACK:return false
 var before:=_state()
 var pack_before:=Inv.count(w.P,id)
 var old_count:=int(before.get(id,0))
 var next:=before.duplicate()
 if deposit:
  if pack_before<amount or old_count+amount>MAX_STACK or (old_count==0 and before.size()>=CAPACITY):
   _notice("No cabe esa cantidad, o ya no está en la mochila.",true)
   return false
  if not Inv.remove(w.P,id,amount):return false
  next[id]=old_count+amount
 else:
  if old_count<amount:return false
  if old_count==amount:next.erase(id)
  else:next[id]=old_count-amount
  Inv.add(w.P,id,amount)
 w.set_meta(KEY,next)
 if not Save.save(w,"",true):
  w.P.inv[id]=pack_before
  w.set_meta(KEY,before)
  _notice("No se pudo guardar. No se movió ningún objeto.",true)
  return false
 _refresh()
 _notice("%d × %s · %s" % [amount,Ref.item_name(id),"guardado" if deposit else "recogido"],false)
 return true

func _notice(t:String,warn:bool) -> void:
 msg.text=t
 msg.modulate=Color("#ffd095" if warn else "#cde8cb")

func _refresh_model() -> void:
 var data:=_state()
 var keys:=data.keys()
 keys.sort()
 var entries:Array=[]
 for id in keys:
  entries.append({"id":String(id),"count":int(data[id]),"label":Ref.item_name(String(id)),"icon":Kit.ico(String(id),64)})
 chest.call("set_contents",entries)

func _refresh() -> void:
 _refresh_model()
 var data:=_state()
 banner.text="%d / %d tipos guardados" % [data.size(),CAPACITY]
 for area in [list_pack,list_chest]:
  for child in area.get_children():
   area.remove_child(child);child.queue_free()
 var bag:=Inv.bag(w.P)
 if bag.is_empty():
  list_pack.add_child(_label("No llevas objetos que guardar.",12,Color("#9aaba0")))
 for id in bag:
  var n:=Inv.count(w.P,String(id))
  var old:=int(data.get(id,0))
  var space:=0 if old==0 and data.size()>=CAPACITY else MAX_STACK-old
  _row(list_pack,String(id),n,true,mini(n,space))
 var keys:=data.keys();keys.sort()
 if keys.is_empty():
  list_chest.add_child(_label("Está vacío. Lo que guardes se verá en el cofre.",12,Color("#9aaba0")))
 for id in keys:
  _row(list_chest,String(id),int(data[id]),false,int(data[id]))

func _row(target:VBoxContainer,id:String,n:int,deposit:bool,all_count:int) -> void:
 var row:=HBoxContainer.new()
 row.add_theme_constant_override("separation",7)
 target.add_child(row)
 row.add_child(Kit.icon_rect(Kit.ico(id,46),29))
 var name_label:=_label("%s × %d" % [Ref.item_name(id),n],12,Color("#f4e9d2"))
 name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 name_label.tooltip_text=Ref.item_name(id)
 row.add_child(name_label)
 var btn:=_button("Guardar" if deposit else "Sacar")
 btn.tooltip_text="Mover un objeto"
 btn.disabled=all_count<1
 btn.pressed.connect(transfer.bind(id,1,deposit))
 row.add_child(btn)
 if all_count>1:
  var all:=_button("×%d" % all_count)
  all.tooltip_text="Mover toda la pila disponible"
  all.pressed.connect(transfer.bind(id,all_count,deposit))
  row.add_child(all)

func _label(t:String,sz:int,col:Color) -> Label:
 var l:=Label.new();l.text=t;l.add_theme_font_size_override("font_size",sz)
 l.add_theme_color_override("font_color",col);return l

func _button(t:String) -> Button:
 return Kit.button(t,Color("#293b30"),Color("#627257"),Color("#f4e9d2"),12,28)

func _build_panel() -> void:
 var layer:=CanvasLayer.new();layer.layer=32;add_child(layer)
 var ui:=Control.new();layer.add_child(ui);ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
 panel=PanelContainer.new();ui.add_child(panel)
 panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
 panel.offset_left=-447;panel.offset_right=-22;panel.offset_top=-239;panel.offset_bottom=239
 var s:=StyleBoxFlat.new();s.bg_color=Color("#141f19ee");s.border_color=Color("#a28859");s.set_border_width_all(1);s.set_corner_radius_all(13)
 s.content_margin_left=15;s.content_margin_right=15;s.content_margin_top=12;s.content_margin_bottom=15
 panel.add_theme_stylebox_override("panel",s)
 var col:=VBoxContainer.new();col.add_theme_constant_override("separation",8);panel.add_child(col)
 var top:=HBoxContainer.new();col.add_child(top)
 var title:=_label("Cofre de la Loma",22,Color("#ead4a6"));title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;top.add_child(title)
 var close:=_button("Cerrar");close.pressed.connect(close_chest);top.add_child(close)
 banner=_label("",12,Color("#adc8ae"));col.add_child(banner)
 var tabs:=TabContainer.new();tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;tabs.custom_minimum_size.y=310;col.add_child(tabs)
 for i in range(2):
  var scroll:=ScrollContainer.new();scroll.name="Mochila" if i==0 else "Dentro del cofre";scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
  tabs.add_child(scroll)
  var rows:=VBoxContainer.new();rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rows.add_theme_constant_override("separation",6);scroll.add_child(rows)
  if i==0:list_pack=rows
  else:list_chest=rows
 msg=_label("",12,Color("#cde8cb"));msg.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;msg.custom_minimum_size.y=34;col.add_child(msg)
 panel.hide()

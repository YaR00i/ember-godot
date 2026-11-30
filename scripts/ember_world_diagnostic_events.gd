extends RefCounted
## Opt-in observer seam. No saved state, logging or allocations while disabled.
static var active=false
static var session:=0
static var _observers:Array[WeakRef]=[]
static func subscribe(observer:Node)->void:
	for ref in _observers:
		if ref.get_ref()==observer:return
	_observers.append(weakref(observer));active=true;session+=1
static func unsubscribe(observer:Node)->void:
	for i in range(_observers.size()-1,-1,-1):
		if _observers[i].get_ref()==null or _observers[i].get_ref()==observer:_observers.remove_at(i)
	active=not _observers.is_empty()
static func record(host:Node,consumer:String,stage:String,data:Dictionary={})->void:
	if not active:return
	for ref in _observers:
		var observer=ref.get_ref()
		if observer!=null:observer.observe(host,consumer,stage,data)

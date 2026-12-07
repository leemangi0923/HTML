const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { createServer } = require('node:http');
const { readFile } = require('node:fs/promises');
const { chromium } = require('playwright');

let server, browser, context, page, origin, errors;
before(async () => {
  const html = await readFile(require('node:path').join(__dirname, '..', 'index.html'));
  const legacyEntry = await readFile(require('node:path').join(__dirname, '..', 'lab-3d.html'));
  server = createServer((req, res) => {
    const pathname = new URL(req.url, 'http://localhost').pathname;
    const data = pathname === '/lab-3d.html' ? legacyEntry : ['/', '/index.html'].includes(pathname) ? html : null;
    if (!data) { res.writeHead(404).end(); return; }
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' }); res.end(data);
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  origin = `http://127.0.0.1:${server.address().port}`;
  browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
});
after(async () => { await browser?.close(); if (server) await new Promise(resolve => server.close(resolve)); });
beforeEach(async () => {
  context = await browser.newContext(); context.setDefaultTimeout(15000); // Allow shared runners time to initialize the full board.
  // Fonts are optional; regression checks must also work offline.
  await context.route('https://fonts.googleapis.com/**', route => route.abort());
  await context.route('https://fonts.gstatic.com/**', route => route.abort());
  page = await context.newPage(); errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin); await page.waitForFunction(() => window.SIM);
  // Stop the live conveyor; circuit checks advance their own deterministic timers.
  await page.evaluate(() => { clearInterval(LIVE.timer); });
});
afterEach(async () => { await context?.close(); assert.deepEqual(errors, [], 'browser JavaScript errors'); });

async function fullState() {
  await page.evaluate(() => {
    setMode('free', pClone(pracRef())); S.selfChk = { '1-4': true }; S.usedFill = false;
    S.elapsed = 1000; buildTerms(); renderAll();
  });
  await page.waitForTimeout(60); // Allow the existing camera requestAnimationFrame to finish.
}

// Lay out real tray stock; counts, footprints, carry consumption and save behavior
// are exercised instead of changing the production preparation checks.
async function stagePreparationKits(){
  await page.evaluate(()=>{for(const kind of ['op','opnut','emscap','fr','dev'])for(const it of trayItems().filter(i=>i.kind===kind&&i.left)){trayTap(it.key);let guard=0;while(UI.carry?.key===it.key&&guard++<20){const p=freeLooseSpot({...UI.carry,x:roomLeft(isOperatorMaterial(kind)?'robotTop':'desk')+500-ROOM_X,y:roomTop(isOperatorMaterial(kind)?'robotTop':'desk')+300-ROOM_Y});if(!p)throw Error('no preparation space: '+it.key);const n=UI.carry.count;UI.carry.vertical=p.vertical;drop(p);if(UI.carry?.count===n)throw Error('preparation stock was rejected: '+it.key+' '+$('#toast').textContent);}}});
}

async function focusPoint(p){await page.evaluate(p=>fitTo({x:p.x-100,y:p.y-75,w:200,h:150}),p);}

async function clickClampHandle(id){const b=await page.locator(`[data-mount-clamp="${id}"] [data-clamp-part="trigger"]`).boundingBox();await page.mouse.click(b.x+b.width/2,b.y+b.height/2);}

async function dragMainPanelTo(x,y){
  const openPanes=[];for(const id of ['togTray','togSide'])if(await page.locator('#'+id).getAttribute('aria-expanded')==='true'){openPanes.push(id);await page.locator('#'+id).click();}await page.waitForTimeout(380);
  await page.evaluate(()=>{if(panelExternalConnected())disconnectForTransport();fit();});await page.waitForTimeout(70);
  const p=await page.evaluate(({x,y})=>{const r=svg.getBoundingClientRect(),v=projectWorkPoint({x:4,y:300});return{x:r.left+(v.x-UI.cam.x)/UI.cam.w*r.width,y:r.top+(v.y-UI.cam.y)/UI.cam.h*r.height,dx:(x-S.panelPos.x)/UI.cam.w*r.width,dy:(y-S.panelPos.y)/UI.cam.h*r.height};},{x,y});
  await page.mouse.move(p.x,p.y);await page.mouse.down();await page.mouse.move(p.x+p.dx,p.y+p.dy,{steps:6});await page.mouse.up();
  for(const id of openPanes)await page.locator('#'+id).click();await page.waitForTimeout(380);
}


test('controller clicks reveal the photo-based service side and restore the perforated cover while contacts stay on rails',async()=>{
  await fullState();await page.evaluate(()=>{S.tool='hand';fitRoom('robot');});
  const before=await page.evaluate(()=>({work:JSON.stringify([S.wires,S.inst,S.ties,S.panelPos]),score:scoreSheet().total,g:controllerGeometry()}));
  const clickController=async()=>{const p=await page.evaluate(()=>{const r=controllerGeometry().rect,k=ROOM.width/2400;return{x:STATION.x-ROOM_X+(r.x+r.w/2)*k,y:ROOM.top-ROOM_Y+(r.y+r.h/2)*k};});await clickWorld(p.x,p.y);};
  await clickController();
  const right=await page.evaluate(()=>{
    const root=$('[data-station-controller]'),g=controllerGeometry(),rails=[...document.querySelectorAll('[data-station-member="depth"]')].slice(4,6);
    const poly=n=>(n.matches('path')?n:n.querySelector('path')).getAttribute('d').match(/-?\d+(?:\.\d+)?/g).map(Number).reduce((a,v,i,ns)=>(i%2||a.push({x:v,y:ns[i+1]}),a),[]);
    const inside=(p,P)=>{const c=P.map((a,i)=>{const b=P[(i+1)%P.length];return((b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x))/Math.hypot(b.x-a.x,b.y-a.y);});return c.every(v=>v>=-.08)||c.every(v=>v<=.08);};
    const contacts=[...document.querySelectorAll('[data-controller-contact]')];
    return{on:S.controllerRight,side:root.dataset.controllerSide,terminals:root.querySelectorAll('[data-controller-terminal]').length,network:root.querySelectorAll('[data-controller-network-port]').length,shield:!!root.querySelector('[data-controller-shield]'),g,
      shadows:contacts.length,allOnRail:contacts.every(n=>poly(n).every(p=>rails.some(r=>inside(p,poly(r))))),work:JSON.stringify([S.wires,S.inst,S.ties,S.panelPos]),score:scoreSheet().total};
  });
  assert.equal(right.on,true);assert.equal(right.side,'open-service');assert.equal(right.terminals,50);assert.equal(right.network,5);assert.equal(right.shield,true);assert.equal(right.shadows,4);assert.equal(right.allOnRail,true);
  assert.ok(Math.abs(right.g.bw-(before.g.back-before.g.cz)*1000)<.001);assert.ok(Math.abs((right.g.back-right.g.cz)*1000-before.g.bw)<.001);
  assert.equal(right.work,before.work);assert.equal(right.score,before.score);
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();await page.evaluate(()=>fitRoom('robot'));assert.equal(await page.evaluate(()=>S.controllerRight),true);
  await clickController();assert.equal(await page.evaluate(()=>S.controllerRight),false);assert.equal(await page.locator('[data-station-controller] [data-controller-face="perforated-cover"]').count(),1);
  await page.evaluate(()=>{SET.shadows=false;applyGraphics();renderAll();});assert.equal(await page.locator('[data-controller-contact]').count(),0);
});

test('loose material placement snaps beside an occupied body or open lid without intersecting it',async()=>{
  const result=await page.evaluate(()=>{setMode('free',newPreparationState());const x=ROOM.deskLeft+500,y=roomTop('desk')+300;trayTap('xtb40');drop({x,y});trayTap('servo');drop({x,y:y-30-44/2-SERVO.h/2});const free=S.floor.length===2&&!UI.carry;const a=looseBounds(S.floor[0]),b=looseBounds(S.floor[1]);return{free,overlap:rectsOverlap(a,b),held:S.floor.map(f=>f.key)};});assert.equal(result.free,true);assert.equal(result.overlap,false);assert.deepEqual(result.held,['xtb40','servo']);

});


test('a carried plate, conveyor, outlet and power cord cannot cover staged desk equipment',async()=>{
  await page.evaluate(()=>{setMode('free',newState(false));S.finished=true;trayTap('smps');dropOnFloor({x:ROOM.deskPanelX+400,y:roomTop('desk')+300});returnCarry();S.tool='hand';renderAll();});
  const before=await page.evaluate(()=>({x:S.floor[0].x+ROOM_X,y:S.floor[0].y+ROOM_Y}));
  const result=await page.evaluate(()=>{
    const p={...S.floor[0]},ok=[],before=JSON.stringify([S.conveyor,S.cables]);for(const[kind,key]of [['conveyor','conveyor'],['outlet','outlet'],['cable','power']]){UI.carry={kind,key,count:1};drop(p);ok.push(UI.carry?.key===key&&UI.carry.count===1);UI.carry=null;}
    return{ok,unchanged:before===JSON.stringify([S.conveyor,S.cables])};
  });assert.deepEqual(result,{ok:[true,true,true],unchanged:true});
  const target=await page.evaluate(()=>({x:ROOM.deskPanelX,y:ROOM.deskPanelY}));await dragMainPanelTo(target.x,target.y);
  assert.deepEqual(await page.evaluate(()=>S.panelPos),{x:0,y:0});assert.match(await page.locator('#toast').textContent(),/겹치/);
  const after=await page.evaluate(()=>({x:S.floor[0].x+ROOM_X,y:S.floor[0].y+ROOM_Y}));for(const axis of ['x','y'])assert.ok(Math.abs(after[axis]-before[axis])<1e-8);
});

test('all preparation stock fits the compact desks without physical overlap and grounding follows the shadow setting',async()=>{
  await page.evaluate(()=>{setMode('free',newPreparationState());trayTap('wood');drop({x:380,y:300});trayTap('panelplate');drop({x:380,y:300});trayTap('opplate');drop(hmiPrepPosition());});
  await stagePreparationKits();
  const measure=()=>page.evaluate(()=>{
    const parts=S.floor.map(f=>{const n=$(`[data-depth-object="floor-${f.id}"]`),b=looseBounds(f),m=floorRect(f);return{key:f.key,x:b.x,y:b.y,w:b.w,h:b.h,m};});
    const collisions=[];for(let i=0;i<parts.length;i++)for(let j=i+1;j<parts.length;j++){const a=parts[i],b=parts[j];if(a.x<b.x+b.w&&a.x+a.w>b.x&&a.y<b.y+b.h&&a.y+a.h>b.y)collisions.push([a.key,b.key]);}
    return{ready:preparationReady(),count:S.floor.length,collisions,contacts:document.querySelectorAll('[data-ground-contact]').length,plc:parts.find(p=>p.key==='plc').m.w,pos:S.floor.some(p=>p.key==='pos'),stock:preparedKit('dev')};
  });
  const before=await measure();assert.equal(before.ready,true);assert.equal(before.count,49);assert.deepEqual(before.collisions,[]);assert.equal(before.contacts,49);assert.equal(before.plc,142);assert.equal(before.pos,false);assert.deepEqual(before.stock,{n:18,m:18,done:true});
  for(const [x,y]of [[-10000,-10000],[10000,10000]]){await page.evaluate(({x,y})=>{fitRoom('desk');UI.cam.w*=.5;UI.cam.h*=.5;UI.cam.x=x;UI.cam.y=y;applyCam();renderOver();},{x,y});assert.deepEqual((await measure()).collisions,[]);}
  await page.evaluate(()=>{SET.shadows=false;applyGraphics();renderAll();});assert.equal((await measure()).contacts,0);assert.deepEqual((await measure()).collisions,[]);
});

test('PLC and positioning card install and lift as one tray unit while retaining the PLC electrical terminal map',async()=>{
  const result=await page.evaluate(()=>{
    setMode('free',newState(false));fillStage(1);positionPanel(ROOM.deskPanelX,ROOM.deskPanelY);buildTerms();
    const tray=trayItems().filter(i=>['plc','pos'].includes(i.key)).map(i=>({key:i.key,name:i.name}));
    trayTap('plc');dropDev({x:440,y:ROW.r1.cy});const pair=S.inst.filter(i=>['plc','pos'].includes(i.type)),adjacent=pair.length===2&&pair[1].x===pair[0].x+DEV.plc.w;
    const terms=!!TERM['PLC.L']&&!!TERM['PLC.P00']&&TERMS.filter(t=>t.dev==='PLC').length===devTerms('plc').length;
    const card=pair.find(i=>i.type==='pos');S.tool='hand';handleTap({x:card.x+DEV.pos.w/2,y:devY(card)+DEV.pos.h/2},{});
    return{tray,adjacent,terms,removed:!S.inst.some(i=>['plc','pos'].includes(i.type)),carry:UI.carry?.key,left:trayItems().find(i=>i.key==='plc').left};
  });assert.deepEqual(result.tray,[{key:'plc',name:'PLC'}]);assert.equal(result.adjacent,true,JSON.stringify(result));assert.equal(result.terms,true,JSON.stringify(result));assert.equal(result.removed,true,JSON.stringify(result));assert.equal(result.carry,'plc');assert.equal(result.left,0);
});

test('real v2.46 saves migrate once without losing completed wiring, inspection or staged stock',async()=>{
  const fixtures=JSON.parse(await readFile(require('node:path').join(__dirname,'fixtures','room-v246.json'),'utf8'));
  const result=await page.evaluate(fixtures=>{
    const old=fixtures.completed;setMode('free',pClone(old));const complete={score:scoreSheet().total,wires:JSON.stringify(S.wires)===JSON.stringify(old.wires),inst:JSON.stringify(S.inst)===JSON.stringify(old.inst),ties:S.ties.length===old.ties.length,judge:judgeRan(),place:panelWorkplace(),pos:{...S.panelPos},op:insideSurface(OPW,'robotTop')};
    const first=JSON.stringify(S);fixState();complete.stable=first===JSON.stringify(S);
    const oldFloor=pClone(fixtures.completed);rebaseRoomObjects(oldFloor,800-oldFloor.panelPos.x,160-oldFloor.panelPos.y);oldFloor.panelPos={x:800,y:160};oldFloor.wood={x:380,y:300};setMode('free',oldFloor);complete.floorFits=rectOnSurface({x:0,y:0,w:PANEL.w,h:PANEL.h},'floor')&&panelOnFloorWood();
    setMode('free',pClone(fixtures.preparing));const stock=S.floor.map(f=>f.key).sort(),boxes=S.floor.map(looseBounds);let overlaps=0;for(let i=0;i<boxes.length;i++)for(let j=i+1;j<boxes.length;j++)if(rectsOverlap(boxes[i],boxes[j],0))overlaps++;
    const prep={stock,overlaps,allOnSurface:S.floor.every(f=>rectOnSurface(looseBounds(f),isOperatorMaterial(f.kind)?'robotTop':'desk')),preparing:isPreparing(),sameIds:S.floor.filter(f=>f.key!=='pos').every(f=>fixtures.preparing.floor.some(o=>o.id===f.id)),wood:rectOnSurface(prepRect('wood',S.wood),'floor')};
    save();return{complete,prep};
  },fixtures);
  assert.deepEqual(result.complete,{score:30,wires:true,inst:true,ties:true,judge:true,place:'desk',pos:{x:0,y:-880},op:true,stable:true,floorFits:true});
  assert.deepEqual(result.prep,{stock:['duct','hmi','plc','servo','xtb40'],overlaps:0,allOnSurface:true,preparing:true,sameIds:true,wood:true});
  const before=await page.evaluate(()=>JSON.stringify({...S,setup:{...S.setup,elapsed:0}}));await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>JSON.stringify({...S,setup:{...S.setup,elapsed:0}})),before);
});

test('four workspaces form a square with desk and tabletop above floor and controller',async()=>{
  await fullState();
  const map=await page.evaluate(()=>({
    areas:ROOM_ORDER.map(id=>({id,...roomArea(id)})),op:{x:OPW.x+ROOM_X,y:OPW.y+ROOM_Y,w:OP.w,h:OP.h},
    front:$('[data-robot-station]').dataset.robotStation,top:$('[data-robot-tabletop]').dataset.robotTabletop,
    stand:$('[data-station-hmi-stand]')?.dataset.stationHmiStand,extras:!!$('[data-tabletop-fixture],[data-tabletop-robot],[data-tabletop-tape]'),score:scoreSheet().total,
    frame:((r)=>({x:r.x,y:r.y,width:r.width,height:r.height}))($('[data-robot-station] rect').getBBox()),table:((r)=>({x:r.x,y:r.y,width:r.width,height:r.height}))($('[data-robot-tabletop] rect').getBBox())
  }));
  assert.deepEqual(map.areas.map(a=>a.id),['desk','floor','robot','robotTop']);
  assert.deepEqual(map.areas.map(a=>[a.id,a.x,a.y,a.w,a.h]),[['desk',-220,-900,1200,800],['floor',-220,-100,1200,800],['robot',980,-100,1200,800],['robotTop',980,-900,1200,800]]);
  assert.equal(map.front,'full-front-frame');assert.equal(map.top,'top-view');assert.equal(map.extras,false);assert.equal(map.stand,'top-view');assert.equal(map.score,30);
  for(const r of [map.frame,map.table])assert.deepEqual(r,{x:0,y:0,width:2400,height:1600});
  const top=map.areas[3];assert.ok(map.op.x>=top.x&&map.op.x+map.op.w<=top.x+top.w&&map.op.y>=top.y&&map.op.y+map.op.h<=top.y+top.h);
  await page.locator('#zRobotTop').click();assert.equal(await page.evaluate(()=>UI.roomFocus),'robotTop');
  assert.equal(await page.evaluate(()=>UI.cam.x+ROOM_X+UI.cam.w/2),top.x+top.w/2);
  await page.locator('#zFit').click();const bounds=await page.evaluate(()=>({x:UI.cam.x+ROOM_X,y:UI.cam.y+ROOM_Y,r:UI.cam.x+UI.cam.w+ROOM_X,b:UI.cam.y+UI.cam.h+ROOM_Y}));
  assert.ok(bounds.x<=map.areas[0].x&&bounds.y<=top.y&&bounds.r>=top.x+top.w&&bounds.b>=top.y+top.h);
});

test('front-to-back profiles share one vanishing point and keep their crossbar joints perpendicular',async()=>{
  const geometry=await page.evaluate(()=>{
    const v={x:1200,y:500},errors=[];
    for(const g of document.querySelectorAll('[data-station-member="depth"]')){
      const n=g.querySelector('path').getAttribute('d').match(/-?\d+(?:\.\d+)?/g).map(Number),p=Array.from({length:4},(_,i)=>({x:n[i*2],y:n[i*2+1]}));
      for(const [a,b]of [[p[0],p[3]],[p[1],p[2]]])errors.push(Math.abs((b.x-a.x)*(v.y-a.y)-(b.y-a.y)*(v.x-a.x))/Math.hypot(b.x-a.x,b.y-a.y));
    }
    const polygon=g=>{const n=g.querySelector('path').getAttribute('d').match(/-?\d+(?:\.\d+)?/g).map(Number);return Array.from({length:4},(_,i)=>({x:n[2*i],y:n[2*i+1]}));};
    const inside=(p,P)=>{const c=P.map((a,i)=>{const b=P[(i+1)%P.length];return((b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x))/Math.hypot(b.x-a.x,b.y-a.y);});return c.every(v=>v>=-.06)||c.every(v=>v<=.06);};
    const rails=[...document.querySelectorAll('[data-station-member="depth"]')],root=$('[data-station-controller]'),m=root.transform.baseVal.consolidate().matrix;
    const feet=[...root.querySelectorAll('rect')].filter(r=>+r.getAttribute('y')===887).map(r=>({x:m.a*(+r.getAttribute('x')+(+r.getAttribute('width'))/2)+m.e,y:m.d*905+m.f}));
    return{count:errors.length,max:Math.max(...errors),feet:feet.every((p,i)=>inside(p,polygon(rails[4+i]))),base:$('[data-station-base]').dataset.stationBase};
  });
  assert.equal(geometry.feet,true);assert.equal(geometry.count,16);assert.ok(geometry.max<.06,JSON.stringify(geometry));assert.equal(geometry.base,'perpendicular-profiles');
});

test('tabletop HMI sits beside the controller-left and task-right bays and a wired task docks by hand without losing work',async()=>{
  await fullState();await page.evaluate(()=>{S.finished=true;S.tool='hand';renderAll();});
  const before=await page.evaluate(()=>({wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),ties:nTies(),score:scoreSheet().total,wood:{x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y},cv:{x:S.conveyor.x+ROOM_X,y:S.conveyor.y+ROOM_Y},term:{...TERM['PLC.L']},op:{x:OPW.x+ROOM_X,y:OPW.y+ROOM_Y},dock:panelDockPosition(),layout:$('[data-station-controller]').getBoundingClientRect().right<$('[data-station-panel-slot]').getBoundingClientRect().left&&insideSurface({x:OPW.x,y:OPW.y},'robotTop')}));
  assert.equal(before.layout,true);assert.equal(before.score,30);
  await dragMainPanelTo(before.dock.x,before.dock.y);
  const mounted=await page.evaluate(()=>({mounted:S.panelDocked,pos:S.panelPos,place:panelWorkplace(),wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),ties:nTies(),score:scoreSheet().total,wood:{x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y},cv:{x:S.conveyor.x+ROOM_X,y:S.conveyor.y+ROOM_Y},term:{...TERM['PLC.L']},op:{x:OPW.x+ROOM_X,y:OPW.y+ROOM_Y},front:PROJECTION.models.filter(r=>/^(panel$|frame-|stopper-|device-|servo$)/.test(r.surface.closest('[data-scene-part]')?.dataset.scenePart||'')).every(r=>r.tx===0&&r.ty===0),outside:bandCurve().slice(1).every(([x,y])=>x<=0||x>=PANEL.w||y<=0||y>=PANEL.h)}));
  assert.equal(mounted.mounted,true);assert.deepEqual(mounted.pos,before.dock);assert.equal(mounted.place,'robot');assert.equal(mounted.front,true);assert.equal(mounted.outside,true);
  for(const k of ['wires','inst','ties','score','term','op'])assert.deepEqual(mounted[k],before[k],k);for(const k of ['wood','cv'])for(const axis of ['x','y'])assert.ok(Math.abs(mounted[k][axis]-before[k][axis])<1e-8,k+'.'+axis);
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();
  assert.equal(await page.evaluate(()=>S.panelDocked),true);assert.deepEqual(await page.evaluate(()=>S.panelPos),before.dock);
  await dragMainPanelTo(await page.evaluate(()=>ROOM.deskPanelX),await page.evaluate(()=>ROOM.deskPanelY));assert.equal(await page.evaluate(()=>S.panelDocked),false);assert.equal(await page.evaluate(()=>panelWorkplace()),'desk');
  await page.evaluate(()=>undo());assert.equal(await page.evaluate(()=>S.panelDocked),true);assert.deepEqual(await page.evaluate(()=>S.panelPos),before.dock);
});

test('enlarged installed task keeps terminal hits, live switches and flat graphics aligned',async()=>{
  await fullState();await page.evaluate(()=>{S.finished=true;S.tool='hand';S.panelDocked=true;const d=panelDockPosition();positionPanel(d.x,d.y);renderAll();fitRoom('robot');});
  for(const flat of [false,true]){
    const state=await page.evaluate(flat=>{
      if(flat){for(const k of GRAPHICS_KEYS)SET[k]=false;applyGraphics();renderAll();}
      const m=S.inst.find(i=>i.type==='mcb'),r=mcbSwRect(m),p={x:r.x+r.w/2,y:r.y+r.h/2},v=projectWorkPoint(p),back=unprojectWorkPoint(v),bounds=$('[data-scene-part="panel"]').getBoundingClientRect(),world=svg.getBoundingClientRect(),width=bounds.width/world.width*UI.cam.w;
      renderAll();applyCam();renderOver();const stable=$('[data-scene-part="panel"]').getBoundingClientRect().width===bounds.width;
      return {p,v,back,width,stable,hit:liveHit(back),click:{x:world.left+(v.x-UI.cam.x)/UI.cam.w*world.width,y:world.top+(v.y-UI.cam.y)/UI.cam.h*world.height},before:LIVE.inp.mcb,score:scoreSheet().total};
    },flat);
    assert.ok(state.width>490&&state.width<520,JSON.stringify(state));assert.equal(state.stable,true);assert.equal(state.hit,'mcb');assert.ok(Math.hypot(state.back.x-state.p.x,state.back.y-state.p.y)<.01);assert.equal(state.score,30);
    await page.mouse.click(state.click.x,state.click.y);assert.equal(await page.evaluate(()=>LIVE.inp.mcb),!state.before);
  }
});

test('dropping on the controller bay returns the task to its starting position',async()=>{
  await page.evaluate(()=>{setMode('free',newState(false));S.finished=true;});
  const invalid=await page.evaluate(()=>({x:STATION.x+150,y:340}));await dragMainPanelTo(invalid.x,invalid.y);
  assert.deepEqual(await page.evaluate(()=>S.panelPos),{x:0,y:0});assert.equal(await page.evaluate(()=>S.panelDocked),false);assert.match(await page.locator('#toast').textContent(),/오른쪽 철판/);
});

test('each workspace keeps its aspect ratio and remains fully visible on desktop, ultrawide and mobile',async()=>{
  await page.locator('[data-home="free"]').click();
  for(const viewport of [{width:1440,height:960},{width:2560,height:900},{width:390,height:844}]){
    await page.setViewportSize(viewport);
    for(const[id,zone]of [['zRobot','robot'],['zRobotTop','robotTop'],['zFloor','floor'],['zDesk','desk']]){
      await page.locator('#'+id).click();
      const r=await page.evaluate(zone=>{const rect=svg.getBoundingClientRect(),a=roomArea(zone),x=UI.cam.x+ROOM_X,y=UI.cam.y+ROOM_Y;return{fills:x<=a.x+.01&&x+UI.cam.w>=a.x+a.w-.01&&y<=a.y+.01&&y+UI.cam.h>=a.y+a.h-.01&&(Math.abs(UI.cam.w-a.w)<.01||Math.abs(UI.cam.h-a.h)<.01),ratio:UI.cam.w/UI.cam.h-rect.width/rect.height,width:ROOM.width,focus:UI.roomFocus};},zone);
      assert.equal(r.fills,true,zone);assert.ok(Math.abs(r.ratio)<1e-6);assert.equal(r.width,1200);assert.equal(r.focus,zone);
    }
  }
  await page.locator('#zFloor').click();await page.setViewportSize({width:1920,height:1080});await page.waitForTimeout(80);
  assert.equal(await page.evaluate(()=>{const a=roomArea('floor'),x=UI.cam.x+ROOM_X,y=UI.cam.y+ROOM_Y;return UI.roomFocus==='floor'&&x<=a.x+.01&&x+UI.cam.w>=a.x+a.w-.01&&y<=a.y+.01&&y+UI.cam.h>=a.y+a.h-.01;}),true);
  await page.locator('#zFit').click();assert.equal(await page.evaluate(()=>UI.roomFocus),null);assert.ok(await page.evaluate(()=>UI.cam.w>=FIT_V.w));
  await page.locator('#zOut').click();assert.ok(await page.evaluate(()=>UI.cam.w>=FIT_V.w),'zooming out of the whole room must not zoom in');
});

test('animated camera changes move continuously without clipping or distortion',async()=>{
  await page.locator('[data-home="free"]').click();await page.locator('#zDesk').click();
  const result=await page.evaluate(async()=>{
    const original=applyCam;let frames=0,inside=true;DEMO.speed=20;
    applyCam=(...args)=>{const result=original(...args),m=svg.getScreenCTM();frames++;inside&&=Math.abs(m.a/m.d-1)<.0001&&!$('#workspaceScene').hasAttribute('clip-path');return result;};
    try{demoCam({x:OPW.x-100,y:OPW.y-100,w:OP.w+200,h:OP.h+200});await new Promise(r=>setTimeout(r,400));return{frames,inside,room:UI.roomFocus};}
    finally{cancelAnimationFrame(DEMO.raf);applyCam=original;}
  });assert.ok(result.frames>0);assert.equal(result.inside,true);assert.equal(result.room,'robotTop');
});

test('focused views allow wheel, pan and pinch across the continuous map without changing work',async()=>{
  await fullState();await page.locator('#zRobotTop').click();
  const before=await page.evaluate(()=>JSON.stringify({...S,elapsed:0}));
  const result=await page.evaluate(async()=>{
    const r=svg.getBoundingClientRect(),cx=r.left+r.width/2,cy=r.top+r.height/2;
    for(let i=0;i<60;i++)svg.dispatchEvent(new WheelEvent('wheel',{clientX:cx,clientY:cy,deltaY:120,cancelable:true}));
    await new Promise(requestAnimationFrame);endCameraGesture();
    const max=UI.cam.w,limit=Math.max(FIT_V.w,FIT_V.h/cameraAspect(r))*2;
    zoomAt(cx,cy,.2);await new Promise(requestAnimationFrame);endCameraGesture();
    UI.gesture={type:'pan',sx:cx,sy:cy,cam0:{...UI.cam},rect:r};beginCameraGesture();
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:cx-10000,clientY:cy-10000,pointerId:1,pointerType:'mouse'}));
    await new Promise(requestAnimationFrame);endCameraGesture();
    const a=roomArea('robotTop'),pan=UI.cam.x+ROOM_X>a.x+a.w&&UI.cam.y+ROOM_Y>a.y+a.h;
    UI.ptrs=new Map([[1,{x:cx-100,y:cy}],[2,{x:cx+100,y:cy}]]);UI.gesture={type:'pinch',d0:200,cam0:{...UI.cam},m0:{x:cx,y:cy},rect:r};beginCameraGesture();
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:cx-1,clientY:cy,pointerId:1,pointerType:'touch'}));
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:cx+1,clientY:cy,pointerId:2,pointerType:'touch'}));
    await new Promise(requestAnimationFrame);endCameraGesture();UI.ptrs.clear();UI.gesture=null;
    return{max,limit,pan,pinch:UI.cam.w<=limit+.01,focus:UI.roomFocus,clip:$('#workspaceScene').getAttribute('clip-path')};
  });
  assert.ok(Math.abs(result.max-result.limit)<.01);assert.equal(result.pan,true);assert.equal(result.pinch,true);assert.equal(result.focus,'robotTop');assert.equal(result.clip,null);
  assert.equal(await page.evaluate(()=>JSON.stringify({...S,elapsed:0})),before);
  await page.getByRole('button',{name:'모든 칸 보기',exact:true}).click();
  assert.equal(await page.evaluate(()=>!UI.roomFocus&&!$('#workspaceScene').hasAttribute('clip-path')&&UI.cam.w>=FIT_V.w),true);
});

test('worker frames show during camera motion, discard edited snapshots and restore exact SVG input',async()=>{
  await fullState();await page.locator('#zPanel').click();
  await page.waitForFunction(()=>frameAtlasCovers(UI.cam)||FRAME_STREAM.disabled,{},{timeout:30000});
  assert.equal(await page.evaluate(()=>FRAME_STREAM.disabled),false);
  const before=await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS),score:scoreSheet().total,frames:FRAME_STREAM.frames}));
  await page.evaluate(()=>{beginCameraGesture();UI.cam.w*=.95;UI.cam.h*=.95;requestCamera(svg.getBoundingClientRect());});
  await page.waitForFunction(()=>FRAME_STREAM.active);
  assert.equal(await page.evaluate(()=>$('#boardWrap').classList.contains('frame-streaming')&&getComputedStyle(gWorld).visibility==='hidden'&&FRAME_STREAM.frames>0),true);
  await page.evaluate(()=>{clearTimeout(wheelEnd);endCameraGesture();});
  assert.equal(await page.evaluate(()=>!FRAME_STREAM.active&&getComputedStyle(gWorld).visibility==='visible'),true);
  const after=await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS),score:scoreSheet().total,frames:FRAME_STREAM.frames}));
  for(const k of ['state','terms','score'])assert.deepEqual(after[k],before[k],k);assert.ok(after.frames>before.frames);
  await page.evaluate(()=>{beginCameraGesture();requestCamera(svg.getBoundingClientRect());fitRoom('floor');});
  await page.waitForTimeout(80);
  assert.equal(await page.evaluate(()=>!FRAME_STREAM.active&&!FRAME_STREAM.gesture&&UI.roomFocus==='floor'),true,'late worker frames cannot reopen a previous room');
  await page.locator('#zPanel').click();
  const changed=await page.evaluate(()=>{
    beginCameraGesture();requestCamera(svg.getBoundingClientRect());const revision=FRAME_STREAM.revision;
    S.wires.pop();buildTerms();renderAll();const discarded=!FRAME_STREAM.active&&FRAME_STREAM.revision>revision&&!frameAtlasCovers(UI.cam);endCameraGesture();
    const t=TERM['PLC.L'],q=unprojectWorkPoint(projectWorkPoint(t));return{discarded,aligned:Math.hypot(q.x-t.x,q.y-t.y)<.01};
  });assert.equal(changed.discarded,true);assert.equal(changed.aligned,true);
  await page.evaluate(()=>{disableFrameStream('test fallback');beginCameraGesture();zoomAt(500,400,.9);clearTimeout(wheelEnd);endCameraGesture();});
  assert.equal(await page.evaluate(()=>!FRAME_STREAM.active&&getComputedStyle(gWorld).visibility==='visible'),true);
});

test('cached surface lookup and attribute matrices agree with geometric references',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    endCameraGesture();const rootInverse=svg.getCTM().inverse();let matrices=true,bindings=true;
    const nodes=[...gWorld.querySelectorAll('[transform]')];
    for(let i=0;i<nodes.length;i+=Math.max(1,Math.floor(nodes.length/200))){const a=svgLocalMatrix(nodes[i]),b=rootInverse.multiply(nodes[i].getCTM());for(const k of ['a','b','c','d','e','f'])matrices&&=Math.abs(a[k]-b[k])<.0001;}
    // Exhaustive surface scan is the reference, independent of the tile index.
    for(const model of PROJECTION.models){const b=model.world;if(!b)continue;
      for(const p of [{x:b.x,y:b.y},{x:b.x+b.w/2,y:b.y+b.h/2},{x:b.x-14.9,y:b.y+b.h/2},{x:b.x+b.w+15.1,y:b.y+b.h}])for(const soft of [false,true]){
        let ref=null,value=-1,weight=0;
        for(const r of PROJECTION.models){if(!r.world||r.termCover)continue;const a=r.world,dx=Math.max(a.x-p.x,0,p.x-a.x-a.w),dy=Math.max(a.y-p.y,0,p.y-a.y-a.h),distance=Math.hypot(dx,dy),w=distance===0?1:soft?Math.max(0,1-distance/15):0,v=r.z*w;if(w&&(v>value||(v===value&&(!ref||r.projectionKey>ref.projectionKey)))){ref=r;value=v;weight=w;}}
        const got=projectionBinding(p.x,p.y,soft);bindings&&=got?.r.projectionKey===ref?.projectionKey&&(!got||Math.abs(got.w-weight)<1e-9);
      }
    }return{matrices,bindings};
  });assert.deepEqual(result,{matrices:true,bindings:true});
});

test('floor accepts wood and drill plates while HMI preparation and other materials use their own desks',async()=>{
  const result=await page.evaluate(()=>{
    setMode('free',newPreparationState());trayTap('panelplate');drop({x:550,y:300});const right=S.setup.panelPlate?.x===550;
    pickPrepObject('panelplate');drop({x:180,y:300});const left=S.setup.panelPlate?.x===180;
    trayTap('opplate');drop({x:380,y:880});const opBlocked=!S.setup.opPlate&&UI.carry?.key==='opplate';drop(hmiPrepPosition());
    const opAllowed=hmiPrepared();trayTap('hmi');drop({x:380,y:1100});const hmiBlocked=!S.floor.length&&UI.carry?.key==='hmi';drop({x:STATION.topX+900-ROOM_X,y:STATION.topY+700-ROOM_Y});
    const hmiAllowed=S.floor.length===1;trayTap('duct');drop({x:380,y:1100});const ductBlocked=S.floor.length===1&&UI.carry?.key==='duct';drop({x:ROOM.deskPanelX+380-ROOM_X,y:roomTop('desk')+250-ROOM_Y});
    return{left,right,opBlocked,opAllowed,hmiBlocked,hmiAllowed,ductBlocked,ductAllowed:S.floor.some(f=>f.kind==='fr'&&insideSurface(f,'desk'))};
  });assert.deepEqual(result,{left:true,right:true,opBlocked:true,opAllowed:true,hmiBlocked:true,hmiAllowed:true,ductBlocked:true,ductAllowed:true});
});

test('legacy room width and row migration preserve wiring, score and stationary wood only once',async()=>{
  const result=await page.evaluate(()=>{
    setMode('free',pClone(pracRef()));S.selfChk={'1-4':true};S.usedFill=false;S.elapsed=1000;positionPanel(900,80);
    S.conveyor={x:130-ROOM_X,y:880-ROOM_Y};S.cables.powerPlaced={x:10-ROOM_X,y:780-ROOM_Y};S.cables.outlet={x:270-ROOM_X,y:785-ROOM_Y};
    const legacy=pClone(S);delete legacy.gridV;delete legacy.tabletopV;delete legacy.fixedOutletV;delete legacy.compactV;delete legacy.plcUnitV;delete legacy.roomWidthV;delete legacy.rowV;legacy.stationV=6;
    const wires=JSON.stringify(legacy.wires),inst=JSON.stringify(legacy.inst),wood={x:legacy.wood.x+ROOM_X,y:legacy.wood.y+ROOM_Y};
    setMode('free',legacy);const migrated=S.panelPos.x,ties=JSON.stringify(S.ties);fixState();save();
    return{x:migrated,stable:S.panelPos.x===migrated&&ties===JSON.stringify(S.ties),place:panelWorkplace(),wires:wires===JSON.stringify(S.wires),inst:inst===JSON.stringify(S.inst),score:scoreSheet().total,
      wood:JSON.stringify(wood)===JSON.stringify({x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y}),cv:insideSurface(S.conveyor,'desk'),power:insideSurface(S.cables.powerPlaced,'desk'),op:insideSurface(OPW,'robotTop')};
  });assert.deepEqual(result,{x:0,stable:true,place:'desk',wires:true,inst:true,score:30,wood:true,cv:true,power:true,op:true});
  await page.reload();await page.waitForFunction(()=>window.SIM);assert.equal(await page.evaluate(()=>S.panelPos.x),0);
});

test('legacy mounted and preparing work rebase to the robot side and tabletop without losing materials',async()=>{
  const result=await page.evaluate(()=>{
    const legacy=pClone(pracRef());legacy.selfChk={'1-4':true};legacy.usedFill=false;legacy.elapsed=1000;legacy.panelDocked=true;legacy.stationV=6;delete legacy.gridV;delete legacy.tabletopV;delete legacy.fixedOutletV;delete legacy.compactV;delete legacy.plcUnitV;delete legacy.rowV;setMode('free',legacy);
    const docked=S.panelDocked&&S.panelPos.x===panelDockPosition().x&&scoreSheet().total===30;
    const prep=newPreparationState();delete prep.gridV;delete prep.tabletopV;delete prep.fixedOutletV;delete prep.compactV;delete prep.plcUnitV;delete prep.rowV;prep.stationV=6;prep.wood={x:380,y:350};prep.setup.panelPlate={x:380,y:350};prep.setup.opPlate={x:380,y:880};prep.floor=[{id:'old-hmi',kind:'op',key:'hmi',x:700,y:900},{id:'old-duct',kind:'fr',key:'duct',pid:'d1',x:380,y:740}];
    setMode('free',prep);const prepared=preparationReady(),hmi=insideSurface(S.floor[0],'robotTop'),duct=insideSurface(S.floor[1],'desk'),wood=insideSurface(S.wood,'floor'),before=JSON.stringify(S);fixState();
    return{docked,prepared,hmi,duct,wood,stable:before===JSON.stringify(S)};
  });assert.deepEqual(result,{docked:true,prepared:false,hmi:true,duct:true,wood:true,stable:true});
});

test('fresh work starts on a bare tiled floor and preparation uses real tray items before the task timer',async()=>{
  await page.locator('[data-home="free"]').click();await page.waitForTimeout(80);
  assert.equal(await page.evaluate(()=>isPreparing()),true);
  assert.equal(await page.locator('#gMat [data-prep-wood]').count(),0);
  assert.equal(await page.locator('#gWorld [data-prep-plate]').count(),0);
  assert.equal(await page.locator('#gWorld [data-scene-part="panel"]').count(),0);
  assert.match(await page.locator('#gMat [data-workspace="floor"] rect').first().getAttribute('fill'),/roomTerrazzo/);
  assert.equal(await page.locator('#pracCap [data-prep="start"]').isDisabled(),true);
  await page.locator('[data-tool="drill"]').click();assert.equal(await page.evaluate(()=>S.tool),'hand');
  await page.evaluate(()=>fitAvoid({x:-60,y:-60,w:940,h:1230}));
  for(const[key,x,y]of [['wood',380,350],['panelplate',380,350]]){
    await page.locator(`[data-key="${key}"]`).click();await clickWorld(x,y);
    assert.equal(await page.evaluate(()=>UI.carry),null,key+' was placed '+JSON.stringify(await page.evaluate(()=>({toast:$('#toast').textContent,p:UI.pointer,cam:UI.cam,rect:svg.getBoundingClientRect().toJSON()}))));
  }
  await page.locator('[data-key="opplate"]').click();await page.locator('#zRobotTop').click();
  const prep=await page.evaluate(()=>hmiPrepPosition());await clickWorld(prep.x,prep.y);assert.equal(await page.evaluate(()=>UI.carry),null);
  const loose=await page.evaluate(()=>({x:STATION.topX+900-ROOM_X,y:STATION.topY+700-ROOM_Y}));
  await page.evaluate(()=>{UI.trayOpen.add('op');renderTray();});
  await page.locator('[data-key="hmi"]').click();await clickWorld(loose.x,loose.y);
  assert.equal(await page.evaluate(()=>S.op.hmi),false);assert.equal(await page.evaluate(()=>S.floor[0].key),'hmi');
  await clickWorld(loose.x,loose.y);assert.equal(await page.evaluate(()=>UI.carry.key),'hmi');
  await page.locator('[data-key="hmi"]').click();assert.equal(await page.evaluate(()=>UI.carry),null);
  await page.locator('[data-key="hmi"]').click();await clickWorld(loose.x,loose.y);
  await stagePreparationKits();
  await page.evaluate(()=>{S.setup.elapsed=42000;save();});
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();
  assert.equal(await page.evaluate(()=>S.elapsed),0);assert.ok(await page.evaluate(()=>S.setup.elapsed>=42000));
  assert.equal(await page.locator('#gMat [data-prep-wood]').count(),1);
  assert.equal(await page.locator('#pracCap [data-prep="start"]').isEnabled(),true);
  await page.locator('#pracCap [data-prep="start"]').click();
  const started=await page.evaluate(()=>({status:S.setup.status,t:S.elapsed,prep:S.setup.elapsed,pos:S.panelPos,wood:{x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y},floor:{x:S.floor[0].x+ROOM_X,y:S.floor[0].y+ROOM_Y},mounted:opPlateMounted()}));
  assert.equal(started.status,'active');assert.ok(started.t<=1000);assert.ok(started.prep>=42000);assert.deepEqual(started.pos,{x:0,y:50});assert.deepEqual(started.wood,{x:380,y:350});assert.deepEqual(started.floor,loose);assert.equal(started.mounted,false);
  await page.locator('#zRobotTop').click();
  const plate=await page.evaluate(()=>({...S.setup.opPlate}));await clickWorld(plate.x,plate.y);assert.equal(await page.evaluate(()=>UI.carry.key),'opplate');
  await page.locator('#zRobotTop').click();assert.equal(await page.evaluate(()=>UI.carry.key),'opplate');
  const dock=await page.evaluate(()=>opDockRect());await clickWorld(dock.x+190,dock.y+85);assert.equal(await page.evaluate(()=>opPlateMounted()),false);
  await page.evaluate(()=>drop(hmiPrepPosition()));
  const staged=await page.evaluate(()=>({...S.floor[0]}));await clickWorld(staged.x,staged.y);assert.equal(await page.evaluate(()=>UI.carry.key),'hmi');await page.locator('#zRobotTop').click();
  const hmi=await page.evaluate(()=>({x:OPW.x+OP.cut.x+OP.cut.w/2,y:OPW.y+OP.cut.y+OP.cut.h/2}));
  await clickWorld(hmi.x,hmi.y);assert.equal(await page.evaluate(()=>S.op.hmi),true);assert.equal(await page.evaluate(()=>S.floor.filter(f=>f.key==='hmi').length),0);
  const fixed=await page.evaluate(()=>{positionPanel(ROOM.deskPanelX,50);renderAll();return{x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y,left:trayItems().find(i=>i.key==='wood').left};});
  assert.deepEqual(fixed,{x:380,y:350,left:0});
});

test('preparation plates and wood can be picked, returned and undone without duplicates or starting early',async()=>{
  await page.evaluate(()=>{setMode('free',newPreparationState());trayTap('wood');drop({x:380,y:350});trayTap('panelplate');drop({x:380,y:350});trayTap('opplate');drop(hmiPrepPosition());});
  await stagePreparationKits();
  await page.evaluate(()=>{pickPrepObject('wood');returnCarry();beginWork();});
  assert.equal(await page.evaluate(()=>isPreparing()),true);assert.equal(await page.evaluate(()=>trayItems().find(i=>i.key==='wood').left),1);
  await page.evaluate(()=>undo());assert.equal(await page.evaluate(()=>!!S.wood),true);assert.equal(await page.evaluate(()=>trayItems().find(i=>i.key==='wood').left),0);
  await page.evaluate(()=>{pickPrepObject('panelplate');drop({x:450,y:350});beginWork();});
  assert.equal(await page.evaluate(()=>isPreparing()),true,'the control plate must fit on the wood');
  await page.evaluate(()=>{pickPrepObject('panelplate');drop({x:380,y:350});pickPrepObject('opplate');beginWork();});
  assert.equal(await page.evaluate(()=>isPreparing()),true,'a held item must be placed');
  const started=await page.evaluate(()=>{drop(hmiPrepPosition());beginWork();const t=S.elapsed;beginWork();return{status:S.setup.status,elapsed:t,stable:S.elapsed===t};});
  assert.deepEqual(started,{status:'active',elapsed:0,stable:true});
});

test('exam and the first lesson prepare before assembly while old saved work keeps its progress',async()=>{
  await page.locator('[data-home="exam"]').click();await page.locator('#modal [data-act="ok"]').click();
  await page.waitForTimeout(1150);
  assert.equal(await page.evaluate(()=>S.elapsed),0);assert.ok(await page.evaluate(()=>S.setup.elapsed>=1000));assert.equal(await page.locator('#btnExam').isDisabled(),true);
  await page.evaluate(()=>save());await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="exam"]').click();
  assert.equal(await page.evaluate(()=>isPreparing()),true);assert.equal(await page.evaluate(()=>S.elapsed),0);
  await page.evaluate(()=>{S.wood={x:380,y:350};S.setup.panelPlate={x:380,y:350};S.setup.opPlate=hmiPrepPosition();});
  await stagePreparationKits();await page.evaluate(()=>beginWork());
  assert.equal(await page.locator('#btnExam').isEnabled(),true);assert.match(await page.locator('#clock').textContent(),/남은/);
  await page.evaluate(()=>pracStart(LESSONS[0].id));assert.equal(await page.evaluate(()=>isPreparing()),true);assert.equal(await page.evaluate(()=>PRAC.state),'run');
  await page.evaluate(()=>{trayTap('hmi');drop({x:STATION.topX+900-ROOM_X,y:STATION.topY+700-ROOM_Y});S.wood={x:380,y:350};S.setup.panelPlate={x:380,y:350};S.setup.opPlate=hmiPrepPosition();});
  await stagePreparationKits();await page.evaluate(()=>{beginWork();});
  assert.equal(await page.evaluate(()=>PRAC.state),'run');assert.equal(await page.evaluate(()=>PRAC.cur.tray),'hmi');
  await page.evaluate(()=>{const old=pClone(pracRef());delete old.wood;setMode('free',old);});
  assert.equal(await page.evaluate(()=>isPreparing()),false);assert.equal(await page.evaluate(()=>opPlateMounted()),true);assert.ok(await page.evaluate(()=>S.wires.length>100));assert.deepEqual(await page.evaluate(()=>({x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y})),{x:380,y:300});
});

test('first assembly lesson and walkthrough fasten all rings on the front before the cap and plate mounting',async()=>{
  const result=await page.evaluate(()=>{
    const st=newState(false);st.setup={status:'active',elapsed:0,opMounted:false,opPlate:hmiPrepPosition(),panelPlate:null};
    PRAC.L=LESSONS[0];PRAC.state='run';setMode('prac',st);PRAC.sig=pracSig();PRAC.good=JSON.stringify(S);
    const take=k=>{if(UI.carry?.key!==k)trayTap(k);};
    take('hmi');drop({x:OPW.x+OP.cut.x+OP.cut.w/2,y:OPW.y+OP.cut.y+OP.cut.h/2});
    for(const[h,a]of Object.entries(OP.answer)){take(a.type);drop(opHole(h));}
    const hint={tray:PRAC.cur.tray,flip:!!PRAC.cur.flip,tx:PRAC.cur.tx,point:PRAC.cur.hl.ring,expected:opHole('h1')};
    const steps=stepsFor(0).map(k=>k.title);
    take('opnut');for(const h of Object.keys(OP.holes))drop(opHole(h));
    const capHint=PRAC.cur.tray;take('emscap');drop(opHole('h6'));
    pickPrepObject('opplate');const dock=opDockRect();drop({x:dock.x+dock.w/2,y:dock.y+dock.h/2});
    const lesson={state:PRAC.state,complete:opAssemblyComplete(),mounted:opPlateMounted(),back:S.opBack};
    const demo=demoScript(),state=newState(true),rings=[];let cap=false,mounted=false;
    for(const step of demo.filter(x=>x.st===0)){
      demoApply(state,step.ops);
      for(const op of step.ops){
        if(op[1][0]==='op'&&op[1][1]==='nuts'){
          const h=op[1][2];rings.push({back:state.opBack,body:!!state.op.dev[h],frontPoint:step.hl.ring.x===state.setup.opPlate.x-OP.w/2+OP.holes[h][0]&&step.hl.ring.y===state.setup.opPlate.y-OP.h/2+OP.holes[h][1]});
        }
        if(op[1][0]==='op'&&op[1][1]==='emsCaps')cap=!!state.op.nuts.h6&&!state.opBack;
        if(op[1][0]==='setup'&&op[1][1]==='opMounted')mounted=Object.keys(state.op.nuts).length===10&&!!state.op.emsCaps.h6;
      }
    }
    return{hint,steps,capHint,lesson,rings,cap,mounted};
  });
  assert.equal(result.hint.tray,'opnut');assert.equal(result.hint.flip,false);assert.match(result.hint.tx,/앞면/);assert.deepEqual(result.hint.point,result.hint.expected);
  assert.ok(result.steps.some(t=>/앞면.*고정 링/.test(t)));assert.equal(result.capHint,'emscap');
  assert.deepEqual(result.lesson,{state:'win',complete:true,mounted:true,back:false});
  assert.equal(result.rings.length,10);for(const ring of result.rings)assert.deepEqual(ring,{back:false,body:true,frontPoint:true});
  assert.equal(result.cap,true);assert.equal(result.mounted,true);
});

test('connected robot, floor and desk let the plate move by its rim while room objects stay put',async()=>{
  await page.evaluate(()=>{setMode('free',pClone(pracRef()));positionPanel(0,0);S.finished=true;S.tool='hand';disconnectForTransport();S.floor.push({id:'loose-test',kind:'dev',key:'relay',x:120,y:720});buildTerms();renderAll();fit();});
  await page.waitForTimeout(100);
  const before=await page.evaluate(()=>({wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),cv:{...S.conveyor},floor:{...S.floor.at(-1)},robot:{x:OPW.x+ROOM_X,y:OPW.y+ROOM_Y},term:{...TERM['PLC.L']},score:scoreSheet().total}));
  const drag=await page.evaluate(()=>{const r=svg.getBoundingClientRect(),p=projectWorkPoint({x:4,y:300});return{x:r.left+(p.x-UI.cam.x)/UI.cam.w*r.width,y:r.top+(p.y-UI.cam.y)/UI.cam.h*r.height,dx:ROOM.deskPanelX/UI.cam.w*r.width,dy:ROOM.deskPanelY/UI.cam.h*r.height};});
  await page.mouse.move(drag.x,drag.y);await page.mouse.down();await page.mouse.move(drag.x+drag.dx,drag.y+drag.dy,{steps:6});await page.mouse.up();
  const after=await page.evaluate(()=>({x:S.panelPos.x,y:S.panelPos.y,place:panelWorkplace(),wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),cv:{x:S.conveyor.x+ROOM_X,y:S.conveyor.y+ROOM_Y},floor:{x:S.floor.at(-1).x+ROOM_X,y:S.floor.at(-1).y+ROOM_Y},robot:{x:OPW.x+ROOM_X,y:OPW.y+ROOM_Y},term:{...TERM['PLC.L']},score:scoreSheet().total,areas:[...gMat.querySelectorAll('[data-workspace]')].map(n=>n.dataset.workspace),upright:PROJECTION.models.filter(r=>r.surface.closest('[data-scene-part]')?.dataset.scenePart?.startsWith('op-')).every(r=>r.tx===0&&r.ty===0),saved:JSON.parse(localStorage.getItem(STORE)).panelPos,gesture:UI.gesture}));
  assert.ok(Math.abs(after.x)<.1,JSON.stringify({x:after.x,y:after.y,place:after.place}));assert.ok(Math.abs(after.y+880)<.01);assert.equal(after.place,'desk');assert.equal(after.wires,before.wires);assert.equal(after.inst,before.inst);assert.deepEqual(after.term,before.term);assert.equal(after.score,before.score);
  for(const [a,b]of [[after.cv,before.cv],[after.floor,before.floor]])for(const axis of ['x','y'])assert.ok(Math.abs(a[axis]-b[axis])<1e-8);assert.ok(Math.abs(after.robot.x-before.robot.x)<1e-6&&Math.abs(after.robot.y-before.robot.y)<1e-6);assert.deepEqual(after.areas,['desk','floor','robot','robotTop']);assert.equal(after.upright,true);assert.equal(after.gesture,null);assert.deepEqual(after.saved,{x:after.x,y:after.y});
  await page.reload();await page.waitForFunction(()=>window.SIM);assert.ok(Math.abs(await page.evaluate(()=>S.panelPos.x))<.1);
});

test('plate drag cancellation and blur flush movement, support flat graphics and undo the room position',async()=>{
  for(const kind of ['cancel','blur']){
    await page.evaluate(kind=>{setMode('free',newState(false));S.finished=true;if(kind==='blur'){for(const k of GRAPHICS_KEYS)SET[k]=false;applyGraphics();}renderAll();fit();},kind);
    await page.waitForTimeout(80);
    const drag=await page.evaluate(()=>{const r=svg.getBoundingClientRect(),p=projectWorkPoint({x:4,y:300});return{x:r.left+(p.x-UI.cam.x)/UI.cam.w*r.width,y:r.top+(p.y-UI.cam.y)/UI.cam.h*r.height,dx:150/UI.cam.w*r.width};});
    await page.mouse.move(drag.x,drag.y);await page.mouse.down();await page.mouse.move(drag.x+drag.dx,drag.y);
    await page.evaluate(kind=>{if(kind==='cancel')svg.dispatchEvent(new PointerEvent('pointercancel',{pointerId:1,bubbles:true}));else window.dispatchEvent(new Event('blur'));},kind);
    await page.mouse.up();
    const state=await page.evaluate(async()=>{const x=S.panelPos.x;await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));return{x,stable:x===S.panelPos.x,gesture:UI.gesture,dragging:document.body.classList.contains('dragging'),saved:JSON.parse(localStorage.getItem(STORE)).panelPos.x};});
    assert.ok(Math.abs(state.x-150)<.1);assert.equal(state.stable,true);assert.equal(state.gesture,null);assert.equal(state.dragging,false);assert.equal(state.saved,state.x);
    await page.evaluate(()=>undo());assert.equal(await page.evaluate(()=>S.panelPos.x),0);
  }
});

test('floor preparation and desk wiring obey the plate location without automatic transfers',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    positionPanel(0,0);buildTerms();renderAll();S.tool='wire';UI.pending=null;tap3(TERM['PLC.L']);const blocked=UI.pending===null&&$('#toast').textContent.includes('책상');
    positionPanel(ROOM.deskPanelX,ROOM.deskPanelY);S.plcLid={t:false,b:false};buildTerms();renderAll();tap3(TERM['PLC.L']);const allowed=UI.pending==='PLC.L';
    S.tool='drill';const holes=JSON.stringify([S.svHoles,frList().map(([,q])=>q.holes)]);tap1({x:SERVO.holes[0][0],y:SERVO.holes[0][1]});
    return{blocked,allowed,drillBlocked:holes===JSON.stringify([S.svHoles,frList().map(([,q])=>q.holes)])&&$('#toast').textContent.includes('바닥'),pos:S.panelPos.x};
  });assert.deepEqual(result,{blocked:true,allowed:true,drillBlocked:true,pos:0});
});

test('floor fabrication includes marking, rails, holes and screws while device and wiring lessons use the desk',async()=>{
  const result=await page.evaluate(()=>{
    setMode('free',newState(false));S.svMarks=[true,true];S.gloves=true;S.tool='drill';tap1({x:SERVO.holes[0][0],y:SERVO.holes[0][1]});const drilled=S.svHoles[0];
    S.marginSide='L';UI.carry={kind:'fr',key:'duct',count:1};const id=availPart('duct');S.fr[id].taped=true;dropFrame({x:SLOT.dL.x+20,y:300});const floorMounted=S.fr[id].stuck;
    S.fr[id].holes=drillPoints(S.fr[id]);S.tool='driver';tap1({x:SLOT.dL.x+20,y:300});const screwed=S.fr[id].bolted;
    positionPanel(ROOM.deskPanelX,ROOM.deskPanelY);UI.carry={kind:'fr',key:'duct',count:1};const next=availPart('duct');S.fr[next].taped=true;dropFrame({x:SLOT.dR.x+20,y:300});const deskBlocked=!S.fr[next].stuck;
    const before=JSON.stringify(S.svHoles);S.tool='drill';tap1({x:SERVO.holes[1][0],y:SERVO.holes[1][1]});const drillBlocked=before===JSON.stringify(S.svHoles);
    const locations=LESSONS.filter(L=>L.ch>=1&&L.ch<=2).map(L=>{const st=pracSetup(L);return{ch:L.ch,x:st.panelPos.x,y:st.panelPos.y,loose:st.floor.every(f=>roomAt(f.x+st.panelPos.x,f.y+st.panelPos.y)===(isOperatorMaterial(f.kind)?'robotTop':'desk'))};});
    return{drilled,floorMounted,screwed,deskBlocked,drillBlocked,lessons:locations.every(l=>l.x===(l.ch===1?0:ROOM.deskPanelX)&&l.y===(l.ch===1?0:ROOM.deskPanelY)&&l.loose)};
  });assert.deepEqual(result,{drilled:true,floorMounted:true,screwed:true,deskBlocked:true,drillBlocked:true,lessons:true});
});

test('preparation requires all HMI, frame and device stock on their designated work surfaces',async()=>{
  await page.evaluate(()=>{setMode('free',newPreparationState());trayTap('opplate');drop(hmiPrepPosition());trayTap('wood');drop({x:380,y:350});trayTap('panelplate');drop({x:380,y:350});beginWork();});
  assert.equal(await page.evaluate(()=>isPreparing()),true);assert.equal(await page.locator('#pracCap [data-prep="start"]').isDisabled(),true);
  await stagePreparationKits();
  assert.deepEqual(await page.evaluate(()=>['op','fr','dev'].map(k=>preparedKit(k))),[{n:22,m:22,done:true},{n:9,m:9,done:true},{n:18,m:18,done:true}]);
  assert.equal(await page.evaluate(()=>S.op.hmi),false);assert.equal(await page.evaluate(()=>S.elapsed),0);
  const first=await page.evaluate(()=>{const f=S.floor.find(f=>f.kind==='dev');pickFloor(f);beginWork();return UI.carry.key;});
  assert.equal(await page.evaluate(()=>isPreparing()),true);await page.evaluate(()=>{returnCarry();});
  assert.equal(await page.evaluate(()=>preparationReady()),false);await stagePreparationKits();await page.evaluate(()=>beginWork());assert.equal(await page.evaluate(()=>isPreparing()),false);
});

test('only an inspected task can dock and four hand-placed quick clamps complete its installation',async()=>{
  await fullState();
  const dock=await page.evaluate(()=>{window.__beforeTransport={cables:pClone(S.cables),leads:pClone(S.convLeads)};delete S.judge;S.tool='hand';return panelDockPosition();});
  await dragMainPanelTo(dock.x,dock.y);assert.equal(await page.evaluate(()=>S.panelDocked),false);assert.match(await page.locator('#toast').textContent(),/동작 검사/);
  await page.evaluate(()=>{UI.carry={kind:'clamp',key:'quickClamp',count:4};dropMountClamp(MOUNT_SLOTS[0]);});
  assert.equal(await page.evaluate(()=>nMountClamps()),0);assert.equal(await page.evaluate(()=>UI.carry.count),4);
  const before=await page.evaluate(()=>{UI.carry=null;S.cables=pClone(window.__beforeTransport.cables);S.convLeads=pClone(window.__beforeTransport.leads);S.judge={key:judgeKey()};disconnectForTransport();return{wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),ties:nTieCut(),score:scoreSheet().total};});
  await dragMainPanelTo(dock.x,dock.y);assert.equal(await page.evaluate(()=>S.panelDocked),true);assert.equal(await page.evaluate(()=>nMountClamps()),0);assert.equal(await page.evaluate(()=>stageDone(5)),false);
  await page.evaluate(()=>{UI.trayOpen.add('fin');renderTray();fitRoom('robot');});await page.locator('[data-key="quickClamp"]').click();
  for(let i=0;i<4;i++){
    const p=await page.evaluate(i=>MOUNT_SLOTS[i],i);await clickWorld(p.x,p.y);
    assert.equal(await page.evaluate(()=>nMountClamps()),i+1);assert.equal(await page.locator('[data-mount-clamp]').count(),i+1);
    if(i<3)assert.equal(await page.evaluate(()=>S.finished),false);
  }
  await page.evaluate(()=>closeModal());
  const after=await page.evaluate(()=>({wires:JSON.stringify(S.wires),inst:JSON.stringify(S.inst),ties:nTieCut(),score:scoreSheet().total}));assert.deepEqual(after,before);
  assert.equal(await page.evaluate(()=>mountingComplete()&&stageDone(5)&&S.finished),true);assert.equal(await page.evaluate(()=>trayItems().find(i=>i.key==='quickClamp').left),0);
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();assert.equal(await page.evaluate(()=>mountingComplete()&&judgeRan()),true);
  await dragMainPanelTo(await page.evaluate(()=>ROOM.deskPanelX),await page.evaluate(()=>ROOM.deskPanelY));assert.deepEqual(await page.evaluate(()=>S.panelPos),dock);assert.match(await page.locator('#toast').textContent(),/클램프/);
  await page.evaluate(()=>{fitRoom('robot');LIVE.inp.mcb=true;});await clickClampHandle('lt');assert.equal(await page.evaluate(()=>nMountClamps()),4);
  await page.evaluate(()=>{LIVE.inp.mcb=false;});
  // The trigger handle is outside the panel rim; it still receives the right hit after 1.3x display scaling.
  await clickClampHandle('lt');assert.equal(await page.evaluate(()=>nMountClamps()),3);assert.equal(await page.evaluate(()=>UI.carry.count),1);
  await page.evaluate(()=>{undo();for(const k of GRAPHICS_KEYS)SET[k]=false;applyGraphics();renderAll();fitRoom('robot');});assert.equal(await page.evaluate(()=>nMountClamps()),4);
  for(const [i,id] of ['lt','lb','rt','rb'].entries()){await clickClampHandle(id);assert.equal(await page.evaluate(()=>nMountClamps()),3-i,id+' releases from its trigger handle');}
  assert.equal(await page.evaluate(()=>nMountClamps()),0);assert.equal(await page.evaluate(()=>UI.carry.count),4);await page.evaluate(()=>returnCarry());
  assert.equal(await page.evaluate(()=>trayItems().find(i=>i.key==='quickClamp').left),4);
  await dragMainPanelTo(await page.evaluate(()=>ROOM.deskPanelX),await page.evaluate(()=>ROOM.deskPanelY));assert.equal(await page.evaluate(()=>panelWorkplace()),'desk');assert.equal(await page.evaluate(()=>judgeRan()),true);
});

test('final mounting practice accepts a plate move but still rejects a real power connection change',async()=>{
  const d=await page.evaluate(()=>{const L=LESSONS.find(l=>l.keys.includes('mount')),st=pracSetup(L);setMode('prac',st);PRAC.L=L;PRAC.state='run';PRAC.cur=null;PRAC.sig=pracSig();PRAC.good=JSON.stringify(S);S.tool='hand';renderAll();disconnectForTransport();window.__cableSig=pracSig().cables;return panelDockPosition();});
  await dragMainPanelTo(d.x,d.y);
  assert.equal(await page.evaluate(()=>PRAC.state),'run',await page.evaluate(()=>JSON.stringify(PRAC.fail)));assert.equal(await page.evaluate(()=>S.panelDocked),true);
  assert.equal(await page.evaluate(()=>pracSig().cables===window.__cableSig),true);
  await page.evaluate(()=>{fitRoom('robot');UI.trayOpen.add('fin');renderTray();});await page.locator('[data-key="quickClamp"]').click();
  for(const p of await page.evaluate(()=>MOUNT_SLOTS))await clickWorld(p.x,p.y);
  assert.equal(await page.evaluate(()=>PRAC.state),'win');assert.equal(await page.evaluate(()=>mountingComplete()),true);
  const state=await page.evaluate(()=>{PRAC.state='run';PRAC.sig=pracSig();S.cables.powerLeads={R:'TB.2.b'};pracAfter();return PRAC.state;});assert.equal(state,'fail');
});

test('clamp stock, legacy mounted work and partial installation save without duplicating clamps',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    const old=pClone(S);delete old.mountClamps;old.finished=true;setMode('free',old);const preserved=S.finished&&nMountClamps()===0&&scoreSheet().total===30;
    trayTap('quickClamp');drop({x:ROOM.deskLeft+1135-ROOM_X,y:roomTop('desk')+300-ROOM_Y});const f=S.floor.find(f=>f.kind==='clamp'),placed=!!f;returnCarry();pickFloor(f);returnCarry();
    S.panelDocked=true;const d=panelDockPosition();positionPanel(d.x,d.y);S.finished=false;trayTap('quickClamp');dropMountClamp(MOUNT_SLOTS[0]);returnCarry();save();
    return{preserved,placed,count:nMountClamps(),left:trayItems().find(i=>i.key==='quickClamp').left,complete:mountingComplete()};
  });assert.deepEqual(result,{preserved:true,placed:true,count:1,left:3,complete:false});
  await page.reload();await page.waitForFunction(()=>window.SIM);assert.equal(await page.evaluate(()=>nMountClamps()),1);assert.equal(await page.evaluate(()=>trayItems().find(i=>i.key==='quickClamp').left),3);
});

test('external HMI wiring leaves TB through the upper-right exit and loops down to the HMI with its helical sleeve',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    const wires=JSON.stringify(S.wires),bad=[];let checked=0;
    for(const pos of [[0,0],[ROOM.deskPanelX,ROOM.deskPanelY],[750,120]]){
      positionPanel(...pos);S.opBack=true;S.helical=2;buildTerms();renderAll();const B=bandCurve(),start=B[0],end=B.at(-1);
      if(Math.abs(start[0]-HOLE.x)>1e-6||Math.abs(start[1]-HOLE.y-1)>1e-6||end[0]<OPW.x||end[0]>OPW.x+OP.w||end[1]<=OPW.y+OP.h||(end[1]>0&&Math.max(...B.map(p=>p[1]))<Math.max(start[1],end[1])+60))bad.push('trunk');
      for(const w of S.wires.filter(isExtWire)){
        const p=TERM[w.a.startsWith('OP.')?w.b:w.a],i=S.wires.indexOf(w),pts=basePts(w,i),q=w.a.startsWith('OP.')?pts.slice().reverse():pts,lane=(((i*7)%13)-6)*1.7,band=bandCurve(lane*.35);
        if(!/^TB\.\d+\.b$/.test(p.id)||Math.hypot(q[0][0]-p.x,q[0][1]-p.y)>p.r+1||q[1][1]<=p.y||band.some(a=>projOn(pts,{x:a[0],y:a[1]}).dist>1e-6))bad.push(w.a+'>'+w.b);
        if(!routeDucts(w.a,w.b).includes('dR'))bad.push('upper exit');checked++;
      }
      if(B.some((p,i)=>i&&p[0]>0&&p[0]<PANEL.w&&p[1]>0&&p[1]<PANEL.h))bad.push('crosses plate');
      const rear=JSON.stringify(B);S.opBack=false;buildTerms();renderAll();const ft=opFrontTerms();
      if(rear!==JSON.stringify(bandCurve()))bad.push('front band');
      for(const w of S.wires.filter(isExtWire)){const i=S.wires.indexOf(w),pts=frontWirePts(w,i,ft),lane=(((i*7)%13)-6)*1.7;if(bandCurve(lane*.35).some(p=>projOn(pts,{x:p[0],y:p[1]}).dist>1e-6))bad.push('front wire');}
      S.opBack=true;buildTerms();renderAll();
      if(SCENE_PARTS.get('band-duct').childElementCount===0||!SCENE_PARTS.get('band-external').querySelector('path')?.getAttribute('d'))bad.push('band paint');
    }
    return{checked,bad,unchanged:wires===JSON.stringify(S.wires),functional:Object.values(getChecks().res).every(r=>r.ok)};
  });assert.ok(result.checked>=27);assert.deepEqual(result.bad,[]);assert.equal(result.unchanged,true);assert.equal(result.functional,true);
});

test('the upper-right bundle exit accepts a hand click without lifting the plate and preserves wrapping on reload',async()=>{
  await fullState();const point=await page.evaluate(()=>{S.helical=1;S.opBack=true;S.tool='hand';for(const[,q]of frList())q.covered=false;buildTerms();renderAll();fitTo({x:HOLE.x-100,y:HOLE.y-80,w:240,h:200});return{x:HOLE.x,y:HOLE.y,pos:JSON.stringify(S.panelPos)};});
  await clickWorld(point.x,point.y);assert.equal(await page.evaluate(()=>S.helical),2);assert.equal(await page.evaluate(()=>JSON.stringify(S.panelPos)),point.pos);
  await page.reload();await page.waitForFunction(()=>window.SIM);assert.equal(await page.evaluate(()=>S.helical),2);
  assert.equal(await page.evaluate(()=>Math.max(...bandNow().map(p=>p[1]))>PANEL.h+120),true);
});

test('reference wiring passes all circuit and conveyor checks and scores 30', async () => {
  await fullState();
  const result = await page.evaluate(() => ({
    circuits: Object.entries(getChecks().res).filter(([, v]) => !v.ok).map(([k]) => k),
    judge: Object.entries(getJudge().res).filter(([, v]) => !v.ok).map(([k]) => k),
    rule7: getJudge().rule7, score: scoreSheet().total,
    counts: [CHECKS.length, JUDGE.length]
  }));
  assert.deepEqual(result.circuits, []); assert.deepEqual(result.judge, []);
  assert.equal(result.rule7, true); assert.equal(result.score, 30);
  assert.deepEqual(result.counts, [15, 11]);
});

test('all ten faults fail inspection, lose points, and pass after their documented repair', async () => {
  const faults = await page.evaluate(() => LESSONS.filter(l => l.fault).map(l => l.id));
  assert.equal(faults.length, 10);
  for (const id of faults) {
    await test(`fault ${id}`, async () => {
      const result = await page.evaluate(id => {
        const lesson = LESSONS.find(l => l.id === id);
        setMode('free', pracSetup(lesson));
        const broken = getJudge();
        const failed = Object.entries(broken.res).filter(([, v]) => !v.ok).map(([k]) => k);
        const scoreBefore = scoreSheet().total;
        lesson.fix(); const fixed = getJudge();
        return { failed, fixed: Object.entries(fixed.res).filter(([, v]) => !v.ok).map(([k]) => k), scoreBefore, scoreAfter: scoreSheet().total };
      }, id);
      assert.ok(result.failed.length > 0, `${id} must be detected`);
      assert.deepEqual(result.fixed, [], `${id} must be repairable`);
      assert.ok(result.scoreAfter > result.scoreBefore, `${id} must affect grading`);
    });
  }
});

test('score navigation highlights missing devices, labels, covers, and failed operations without changing work', async () => {
  await fullState();
  await page.evaluate(() => { delete S.op.labels.L_hmi; S.tbCover = false; S.wires = S.wires.filter(w => pairKey(w.a,w.b) !== pairKey('R3.5','PLC.N')); renderAll(); });
  for (const no of ['3-4', '(5)', '2-3']) {
    const before = await page.evaluate(() => { const { opBack, elapsed, ...rest } = S; return JSON.stringify(rest); });
    await page.locator('#btnScore').click();
    await page.locator(`[data-act="score-locate"][data-no="${no}"]`).click();
    assert.equal(await page.locator('#modal').isHidden(), true);
    assert.ok(await page.locator('#inspectionMarks .inspect-mark').count() > 0);
    const finite = await page.evaluate(() => Object.values(UI.cam).every(Number.isFinite)); assert.ok(finite);
    assert.equal(await page.evaluate(() => { const { opBack, elapsed, ...rest } = S; return JSON.stringify(rest); }), before);
  }
  await page.evaluate(() => { S.inst = S.inst.filter(i => names()[i.id] !== 'PLC'); buildTerms(); renderAll(); });
  await page.locator('#btnScore').click(); await page.locator('[data-no="1-1"]').click();
  assert.ok(await page.locator('#inspectionMarks rect').count() > 0);
});

test('search accepts symbols and Korean names; typing shortcuts does not operate tools', async () => {
  await fullState();
  await page.locator('#btnFind').click();
  for (const [query, expected] of [['PLC P20', 'PLC.P20'], ['TB 1번', 'TB.1.t'], ['부저', 'OP.BZ.1']]) {
    await page.locator('#termQuery').fill(query);
    assert.ok(await page.locator(`[data-term="${expected}"]`).count() > 0, query);
  }
  await page.locator('#termQuery').fill(''); await page.locator('#termQuery').pressSequentially('wz');
  assert.equal(await page.evaluate(() => S.tool), 'hand');
  assert.equal(await page.evaluate(() => !!UI.lens), false);
  await page.locator('#termQuery').fill('unknown-terminal');
  assert.equal(await page.locator('#termResults button').count(), 0);
  assert.match(await page.locator('#termCount').textContent(), /검색 결과가 없어요/);
  await page.locator('#termQuery').press('Escape');
  assert.equal(await page.locator('#termSearch').isHidden(), true);
  assert.equal(await page.locator('#btnFind').getAttribute('aria-expanded'), 'false');
});

test('search flips to rear terminals and traces actual wires, not reference answers', async () => {
  await fullState(); await page.evaluate(() => { S.opBack = false; buildTerms(); renderAll(); });
  await page.locator('#btnFind').click(); await page.locator('#termQuery').fill('OP.BZ.1');
  await page.locator('[data-term="OP.BZ.1"][data-trace="1"]').click();
  assert.equal(await page.evaluate(() => S.opBack), true);
  assert.ok(await page.locator('#inspectionMarks .inspect-wire').count() > 0);
  assert.equal(await page.evaluate(()=>{const t=projectWorkPoint(TERM['OP.BZ.1']),c=UI.cam;return UI.roomFocus==='robotTop'&&t.x>=c.x&&t.x<=c.x+c.w&&t.y>=c.y&&t.y<=c.y+c.h;}),true,'search keeps its terminal visible in its own room');
  await page.locator('#zFit').click();
  assert.ok(await page.evaluate(() => {
    const ids = tracedTermIds(UI.inspection.id), c = UI.cam;
    return S.wires.filter(w => ids.has(w.a) && ids.has(w.b)).every((w) => (wirePts(w, S.wires.indexOf(w)) || []).every(([x,y]) => x >= c.x && x <= c.x + c.w && y >= c.y && y <= c.y + c.h));
  }), 'the entire highlighted wire path fits in view');
  assert.equal(await page.locator('#termSearch').isHidden(), true);
  await page.evaluate(() => { S.wires = [{ a: 'PLC.P20', b: 'TB.1.t' }]; inspectTerms('PLC.P20', true); });
  const connected = await page.evaluate(() => [...tracedTermIds('PLC.P20')]);
  assert.ok(connected.includes('TB.1.b'), 'fixed terminal block common is included');
  assert.ok(!connected.includes('OP.BZ.1'), 'reference wiring is not used');
  assert.equal(await page.locator('#inspectionMarks .inspect-wire').count(), 2, 'the actual R source lead is also traced');
  assert.ok(await page.evaluate(()=>tracedTermIds('PLC.P20').has('PWR.R')));
  await page.keyboard.press('Escape'); assert.equal(await page.locator('#inspectionMarks').count(), 0);
});

test('empty work has no searchable terminals; highlights clear on mode changes', async () => {
  await page.locator('[data-home="free"]').click(); await page.locator('#btnFind').click();
  await page.locator('#termQuery').fill('PLC'); assert.equal(await page.locator('#termResults button').count(), 0);
  await fullState(); await page.evaluate(() => { inspectTerms('PLC.P20', true); setMode('exam', { ...newState(false), exam: { on: true } }); showScore(); });
  assert.equal(await page.locator('#inspectionMarks').count(), 0);
  assert.equal(await page.locator('[data-act="score-locate"]').count(), 0);
  assert.equal(await page.locator('#btnScore').isHidden(), true);
});

test('free and exam work survive reload independently, including electrical state and grading', async () => {
  await fullState();
  // Freeze work time in the menu before taking the snapshot; beforeunload saves again.
  const saved = await page.evaluate(() => { showHome(); save(); return { state: JSON.parse(localStorage.getItem(STORE)), score: scoreSheet().total }; });
  await page.reload(); await page.waitForFunction(() => window.SIM);
  assert.deepEqual(await page.evaluate(() => JSON.parse(localStorage.getItem(STORE))), saved.state);
  assert.equal(await page.evaluate(() => scoreSheet().total), saved.score);
  await page.evaluate(() => { const st = pClone(S); st.exam = { on: true }; st.elapsed = 123000; st.op.labels.L_hmi = '시험'; setMode('exam', st); save(); });
  await page.reload(); await page.waitForFunction(() => window.SIM);
  await page.locator('[data-home="exam"]').click();
  assert.equal(await page.evaluate(() => MODE), 'exam');
  assert.equal(await page.evaluate(() => S.op.labels.L_hmi), '시험');
  assert.equal(await page.evaluate(() => JSON.parse(localStorage.getItem(STORE)).op.labels.L_hmi), saved.state.op.labels.L_hmi);
});

test('mobile search remains within the board and location navigation works', async () => {
  await page.setViewportSize({ width: 390, height: 844 }); await fullState();
  await page.locator('#btnFind').click(); await page.locator('#termQuery').fill('PLC P20');
  const bounds = await page.locator('#termSearch').boundingBox();
  assert.ok(bounds.x >= 0 && bounds.x + bounds.width <= 390);
  await page.locator('[data-term="PLC.P20"][data-trace="0"]').click();
  assert.equal(await page.locator('#termSearch').isHidden(), true);
  assert.equal(await page.locator('#inspectionMarks .inspect-mark').count(), 1);
});

test('every available score location on an empty board has finite visible marks', async () => {
  await page.locator('[data-home="free"]').click();
  await page.locator('#btnScore').click();
  const targets = await page.locator('[data-act="score-locate"]').evaluateAll(buttons => buttons.map(b => b.dataset.no));
  assert.ok(targets.length >= 10);
  for (const no of targets) {
    await page.evaluate(no => locateScore(no), no);
    assert.ok(await page.locator('#inspectionMarks .inspect-mark').count() > 0, no);
    assert.ok(await page.evaluate(() => Object.values(UI.cam).every(Number.isFinite)), no);
  }
});

async function clickWorld(x, y) {
  const p = await page.evaluate(({x,y}) => { const r = svg.getBoundingClientRect(),p=projectWorkPoint({x,y}); return { x:r.left+(p.x-UI.cam.x)/UI.cam.w*r.width, y:r.top+(p.y-UI.cam.y)/UI.cam.h*r.height }; }, {x,y});
  await page.mouse.click(p.x,p.y);
}

test('elevated faces move around fixed bases and their wire terminal hardware stays aligned on both views',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    hideHome();S.finished=true;UI.detail=false;renderWorld(false);
    const i=S.inst.find(i=>i.type==='smps'),r=PROJECTION.owners.get('device-'+i.id),before=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS),wire=S.wires[0],route=wirePts(wire,0),nodes=[...gWorld.children];
    const t=TERM['SMPS.L'],terminal=SCENE_PARTS.get('device-'+i.id).querySelector(`use[x="${F(t.x)}"][y="${F(t.y)}"]`),extra=[...gWorld.querySelectorAll('[data-project-at] use')].find(n=>+n.getAttribute('x')===t.x&&+n.getAttribute('y')===t.y);
    const at=n=>new DOMPoint(t.x,t.y).matrixTransform(svgLocalMatrix(n));let aligned=true,anchored=true,inverse=true;const offsets=[];
    for(const sign of [-1,1]){
      const b=r.world,w=900,h=700;UI.cam={x:b.x+b.w/2+sign*260-w/2,y:b.y+b.h/2-h/2,w,h};applyCam();offsets.push(r.tx);
      const a=at(terminal),c=at(extra);aligned&&=Math.hypot(a.x-c.x,a.y-c.y)<.04;const shown=projectWorkPoint(t),picked=unprojectWorkPoint(shown);inverse&&=Math.hypot(picked.x-t.x,picked.y-t.y)<.04;
      const baseX=sign>0?b.x+b.w:b.x,m=svgLocalMatrix(r.sideX),vertices=projectionCommands(r.sideX.getAttribute('d')).flatMap(c=>{const p=[];for(let k=0;k<c.v.length;k+=2)p.push(new DOMPoint(c.v[k],c.v[k+1]).matrixTransform(m));return p;});
      anchored&&=vertices.some(p=>Math.abs(p.x-baseX)<.04)&&Math.abs(svgLocalMatrix(r.node).e)<.001;
    }
    const moved=offsets[0]>0&&offsets[1]<0;
    return{moved,anchored,aligned,inverse,state:before===JSON.stringify({...S,elapsed:0}),terms:terms===JSON.stringify(TERMS),route:route===wirePts(wire,0),nodes:nodes.every(n=>n.isConnected)};
  });
  for(const[k,v]of Object.entries(result))assert.equal(v,true,k);
});

test('connected duct top faces meet at every junction after horizontal and vertical camera movement',async()=>{
  await fullState();
  const errors=await page.evaluate(()=>{
    hideHome();for(const[,q]of frList())q.covered=false;UI.detail=false;renderWorld(false);const errors=[];
    for(const[x,y]of [[-300,-160],[500,500]]){UI.cam={x,y,w:900,h:700};applyCam();
      for(const j of JUNC){const vertical=PROJECTION.models.find(r=>r.kind==='duct'&&r.box[0]===SLOT[j.v].x&&r.box[1]===SLOT[j.v].y),horizontal=PROJECTION.models.find(r=>r.kind==='duct'&&r.box[0]===SLOT[j.d].x&&r.box[1]===SLOT[j.d].y),p=new DOMPoint(j.id.endsWith('L')?j.x+j.w:j.x,j.y+j.h/2),a=p.matrixTransform(svgLocalMatrix(vertical.face)),b=p.matrixTransform(svgLocalMatrix(horizontal.face));if(Math.hypot(a.x-b.x,a.y-b.y)>.02)errors.push(j.id);}
    }return errors;
  });
  assert.deepEqual(errors,[]);
});

test('projected terminals and the raised MCB handle accept their visible positions after a wide pan',async()=>{
  await fullState();
  const target=await page.evaluate(()=>{hideHome();S.finished=true;S.opBack=false;S.xtbClosed={};S.tool='wire';buildTerms();renderAll();const t=TERM['XTB1.A1'];UI.cam={x:t.x-140,y:t.y-300,w:900,h:700};applyCam();return{x:t.x,y:t.y};});
  await clickWorld(target.x,target.y);assert.equal(await page.evaluate(()=>UI.pending),'XTB1.A1');
  const handle=await page.evaluate(()=>{UI.pending=null;S.tool='hand';LIVE.inp.mcb=false;renderAll();const i=S.inst.find(i=>i.type==='mcb'),b=mcbSwRect(i);UI.cam={x:i.x-35,y:devY(i)-50,w:140,h:170};applyCam();return{x:b.x+b.w-1,y:b.y+b.h/2};});
  await clickWorld(handle.x,handle.y);assert.equal(await page.evaluate(()=>LIVE.inp.mcb),true);
});

test('every fitted device and both operator-panel faces have stable relief without changing work during camera movement',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    const missing=S.inst.filter(i=>!SCENE_PARTS.get('device-'+i.id)?.querySelector('[data-relief]')).map(i=>i.type);
    const servo=!!SCENE_PARTS.get('servo').querySelector('[data-relief]');
    const cameras=[{x:-180,y:0,w:800,h:600},{x:440,y:70,w:800,h:600}];let stable=true,front=false,back=false;
    for(const rear of [false,true]){S.opBack=rear;buildTerms();renderWorld(false);const before=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS),score=scoreSheet().total;
      const op=SCENE_PARTS.get(rear?'op-back':'op-front');if(rear)back=!!op.querySelector('[data-relief-kind="op-lamp"]');else front=!!op.querySelector('[data-relief-kind="round-graphite"]');
      const nodes=[...gWorld.children];for(const c of cameras){UI.cam=c;applyCam();stable&&=before===JSON.stringify({...S,elapsed:0})&&terms===JSON.stringify(TERMS)&&score===scoreSheet().total&&nodes.every(n=>n.isConnected);}
    }
    return {missing,servo,front,back,stable,glass:reliefNodes.some(r=>r.kind==='glass'),fins:reliefNodes.some(r=>r.kind==='finned')};
  });
  assert.deepEqual(result.missing,[]);for(const k of ['servo','front','back','stable','glass','fins'])assert.equal(result[k],true,k);
});

test('photo-based IO-link covers open and close at their original coordinates without changing wiring',async()=>{
  await fullState();await page.evaluate(()=>{hideHome();S.finished=true;S.opBack=false;S.tool='hand';UI.carry=null;buildTerms();renderAll();});
  const initial=await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires),devices:S.inst.filter(i=>i.type.startsWith('xtb')).map(i=>({id:i.id,type:i.type,x:i.x,y:devY(i),w:DEV[i.type].w}))}));
  for(const i of initial.devices){
    await page.evaluate(i=>fitTo({x:i.x-12,y:i.y-45,w:i.w+24,h:120}),i);
    await clickWorld(i.x+i.w/2,i.y+28);
    assert.equal(await page.evaluate(id=>S.xtbClosed[id],i.id),false);
    const body=page.locator(`[data-scene-part="device-${i.id}"]`);
    assert.equal(await body.locator('[data-xtb-terminal]').count(),i.type==='xtb40'?40:50);
    assert.equal(await body.locator('[data-xtb-lid="open"]').count(),1);
    assert.equal(await body.locator('[data-xtb-release]').count(),1);
    await clickWorld(i.x+i.w/2,i.y-15);
    assert.equal(await page.evaluate(id=>S.xtbClosed[id],i.id),true,await page.evaluate(()=>$('#toast').textContent));
    assert.equal(await body.locator('[data-xtb-lid="open"]').count(),0);
  }
  assert.deepEqual(await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires)})),{terms:initial.terms,wires:initial.wires});
  assert.deepEqual(await page.evaluate(()=>Object.entries(getChecks().res).filter(([,r])=>!r.ok).map(([id])=>id)),[]);
  await page.evaluate(()=>{showHome();save();});await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.locator('[data-scene-part="lids"] [data-xtb-lid="closed"]').count(),2);
});

test('photo housing sides stay attached on both views and reuse their vent artwork during camera movement',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    hideHome();S.finished=true;renderAll();
    const state=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS),rows=reliefNodes.filter(r=>PHOTO_HOUSINGS.has(r.kind));
    const nodes=rows.map(r=>[r,...r.sideArt.querySelectorAll('*')]);let attached=true,reused=true,visible=true,unmirrored=true;
    for(const sign of [-1,1])for(const offset of [217,260]){
      UI.cam={x:380+sign*offset-650,y:300+(offset===217?-140:140)-488,w:1300,h:976};applyCam();
      for(const r of rows){
        const [x,y,w,h]=r.box,dx=+r.node.dataset.sideX,dy=+r.node.dataset.sideY,ex=dx>=0?x+w:x;
        const m=svgLocalMatrix(r.sidePlane),parent=svgLocalMatrix(r.node);
        const base=new DOMPoint(ex,y+h/2).matrixTransform(parent),front=new DOMPoint(ex-dx,y+h/2-dy).matrixTransform(parent);
        const ends=[new DOMPoint(0,h/2).matrixTransform(m),new DOMPoint(50,h/2).matrixTransform(m)];
        attached&&=ends.some(p=>Math.hypot(p.x-base.x,p.y-base.y)<.01)&&ends.some(p=>Math.hypot(p.x-front.x,p.y-front.y)<.01);
        visible&&=r.sidePlane.getAttribute('display')==='inline';unmirrored&&=m.a>0;
        if(r.ratingLabel)visible&&=r.ratingLabel.getAttribute('display')===(sign<0?'inline':'none');
        if(r.capPlane){
          const ey=dy>=0?y+h:y,cm=svgLocalMatrix(r.capPlane),baseCap=new DOMPoint(x+w/2,ey).matrixTransform(parent),frontCap=new DOMPoint(x+w/2-dx,ey-dy).matrixTransform(parent);
          const capEnds=[new DOMPoint(0,w/2).matrixTransform(cm),new DOMPoint(50,w/2).matrixTransform(cm)];
          attached&&=capEnds.some(p=>Math.hypot(p.x-baseCap.x,p.y-baseCap.y)<.01)&&capEnds.some(p=>Math.hypot(p.x-frontCap.x,p.y-frontCap.y)<.01);
          visible&&=r.capPlane.getAttribute('display')==='inline'&&r.capPlane.querySelector('[data-housing-cap-top]').getAttribute('display')===(dy<0?'inline':'none');
        }
      }
      reused&&=nodes.every(([r,...children])=>children.every(n=>n.isConnected&&r.sideArt.contains(n)));
    }
    SET.relief=false;applyCam();const flat=rows.every(r=>r.node.getAttribute('display')==='none'&&r.face.getAttribute('transform')==='translate(0 0)');
    SET.relief=true;applyCam();
    return{types:rows.map(r=>r.kind).sort(),attached,reused,visible,unmirrored,flat,state:state===JSON.stringify({...S,elapsed:0}),terms:terms===JSON.stringify(TERMS)};
  });
  assert.deepEqual(result.types,['mcb','plc','servo','smps']);
  for(const[k,v]of Object.entries(result))if(k!=='types')assert.equal(v,true,k);
});

test('redrawn PLC covers still open at their displayed positions and preserve wiring and cover locks',async()=>{
  await fullState();
  await page.evaluate(()=>{hideHome();S.finished=true;S.opBack=false;S.tool='hand';UI.carry=null;S.tbCover=false;for(const[,q]of frList())q.covered=false;renderAll();});
  const hinge=await page.evaluate(()=>{const i=S.inst.find(i=>i.type==='smps'),y=devY(i),a=smpsShieldRect(i.x,y,true,true),b=smpsShieldRect(i.x,y,true,false),c=smpsShieldRect(i.x,y,false,true),d=smpsShieldRect(i.x,y,false,false);return{top:Math.abs(a.y+a.h-b.y)<.01,bottom:Math.abs(c.y-d.y-d.h)<.01,inside:b.y>=y&&d.y+d.h<=y+DEV.smps.h};});assert.deepEqual(hinge,{top:true,bottom:true,inside:true});
  const initial=await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires)}));
  for(const top of [true,false]){
    await page.evaluate(()=>{const i=S.inst.find(i=>i.type==='plc');fitTo({x:i.x-25,y:devY(i)-35,w:170,h:170});});
    for(const closed of [true,false]){
      assert.equal(await page.evaluate(top=>S.plcLid[top?'t':'b'],top),closed);
      const hit=await page.evaluate(top=>{const r=plcLidRect(top);return{x:r.x+r.w/2,y:r.y+r.h/2};},top);
      await clickWorld(hit.x,hit.y);
      assert.equal(await page.evaluate(top=>S.plcLid[top?'t':'b'],top),!closed);
      const locked=await page.evaluate(top=>{const t=devTerms('plc').find(t=>t.d===(top?'up':'down'));return!!wireLock('PLC.'+t.k,'TB.1.t');},top);
      assert.equal(locked,!closed);
    }
  }
  assert.deepEqual(await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires)})),initial);
});

test('SMPS transparent shields operate independently with cover locks, pending wire, undo and save migration',async()=>{
  await fullState();await page.evaluate(()=>{hideHome();S.finished=true;S.opBack=false;S.tool='hand';S.tbCover=false;for(const[,q]of frList())q.covered=false;renderAll();const i=S.inst.find(i=>i.type==='smps');fitTo({x:i.x-30,y:devY(i)-25,w:110,h:150});});
  const initial=await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires)}));
  for(const top of [true,false]){
    const hit=await page.evaluate(top=>{const b=smpsLidRect(top);return{x:b.x+b.w/2,y:b.y+b.h/2};},top);
    await clickWorld(hit.x,hit.y);
    assert.equal(await page.evaluate(top=>S.smpsLid[top?'t':'b'],top),true);
    const blocked=await page.evaluate(top=>wireLock(top?'SMPS.V1':'SMPS.L','MCB.T1'),top);assert.match(blocked,/SMPS.*보호판/);
  }
  assert.equal(await page.locator('[data-scene-part="lids"] [data-smps-shield][data-shield-state="closed"]').count(),2);
  await page.evaluate(()=>{S.tool='wire';UI.pending='MCB.T1';renderTools();});
  const lower=await page.evaluate(()=>{const b=smpsLidRect(false);return{x:b.x+b.w/2,y:b.y+b.h/2};});await clickWorld(lower.x,lower.y);
  assert.deepEqual(await page.evaluate(()=>({...S.smpsLid,pending:UI.pending,lock:wireLock('SMPS.L','MCB.T1')})),{t:true,b:false,pending:'MCB.T1',lock:''});
  await page.evaluate(()=>undo());assert.deepEqual(await page.evaluate(()=>S.smpsLid),{t:true,b:true});
  assert.deepEqual(await page.evaluate(()=>({terms:JSON.stringify(TERMS),wires:JSON.stringify(S.wires)})),initial);
  await page.evaluate(()=>{UI.pending=null;showHome();save();});await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.deepEqual(await page.evaluate(()=>S.smpsLid),{t:true,b:true});
  await page.evaluate(()=>{delete S.smpsLid;save();});await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.deepEqual(await page.evaluate(()=>S.smpsLid),{t:false,b:false});
  assert.deepEqual(await page.evaluate(()=>JSON.stringify(S.wires)),initial.wires);
});

test('stopper occlusion reverses with the view, all constrained solids paint in depth order, and the visible stopper is clickable',async()=>{
  await fullState();
  const target=await page.evaluate(()=>{
    hideHome();S.finished=true;S.guide=false;S.wires=[];S.ties=[];S.helical=0;S.tool='hand';renderAll();
    const i=S.inst.find(i=>i.type==='pos'),st=S.stoppers.find(st=>st.rail===i.rail&&Math.abs(st.x-i.x-DEV[i.type].w)<.1);
    return{paper:{x:st.x+2,y:ROW[RAIL_ROW[st.rail]].cy},device:'device-'+i.id,stopper:'stopper-'+st.rail+'-'+F(st.x),count:S.stoppers.length,installed:S.inst.length};
  });
  for(const sign of [-1,1])for(const vertical of [-150,0,150]){
    const view=await page.evaluate(({sign,vertical,target})=>{
      UI.cam={x:380+sign*260-650,y:300+vertical-488,w:1300,h:976};applyCam();
      // Make decorative sides participate in this geometry-only hit probe, without changing their paint.
      for(const r of reliefNodes){r.sideX.style.pointerEvents='all';r.sideY.style.pointerEvents='all';}
      const q=projectWorkPoint(target.paper),rect=svg.getBoundingClientRect(),leaf=document.elementFromPoint(rect.left+(q.x-UI.cam.x)/UI.cam.w*rect.width,rect.top+(q.y-UI.cam.y)/UI.cam.h*rect.height);
      const wrong=DEPTH.lastPairs.filter(([a,b])=>!(a.compareDocumentPosition(b)&Node.DOCUMENT_POSITION_FOLLOWING));
      return{hit:leaf?.closest('[data-depth-object]')?.dataset.depthObject,wrong:wrong.length,pick:unprojectWorkPoint(q)};
    },{sign,vertical,target});
    assert.equal(view.hit,sign>0?target.stopper:target.device);assert.equal(view.wrong,0);
    if(sign>0)assert.ok(Math.hypot(view.pick.x-target.paper.x,view.pick.y-target.paper.y)<.02);
  }
  const churn=await page.evaluate(()=>{const obs=new MutationObserver(()=>{});obs.observe(gWorld,{childList:true});renderWorld(false);applyCam();const n=obs.takeRecords().length;obs.disconnect();return n;});assert.equal(churn,0,'same geometry and camera must retain the solid paint order');
  await clickWorld(target.paper.x,target.paper.y);
  assert.deepEqual(await page.evaluate(()=>({count:S.stoppers.length,installed:S.inst.length})),{count:target.count-1,installed:target.installed});
  await page.evaluate(()=>undo());assert.equal(await page.evaluate(()=>S.stoppers.length),target.count);
});

test('terminal strip clear cover follows its body while terminal screws and connected wire hardware stay aligned',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    hideHome();S.finished=true;S.smpsLid={t:true,b:true};renderAll();const i=tbInst(),body=SCENE_PARTS.get('device-'+i.id),cells=body.querySelectorAll('[data-tb-cell]').length;
    const state=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS);let aligned=true,covered=true;
    for(const sign of [-1,1]){UI.cam={x:380+sign*260-650,y:-188,w:1300,h:976};applyCam();
      for(const id of ['TB.1.t','TB.1.b','SMPS.L','SMPS.V1','OP.BZ.1','OP.PB1.3','OP.WL1.+']){const t=TERM[id],local=t.op?{x:t.x-OPW.x,y:t.y-OPW.y}:t,owner=t.op?SCENE_PARTS.get('op-back'):id.startsWith('TB')?body:SCENE_PARTS.get('device-'+S.inst.find(i=>i.type==='smps').id),screw=owner.querySelector(`use[x="${F(local.x)}"][y="${F(local.y)}"]`),wire=[...gWorld.querySelectorAll('[data-project-at] use')].find(n=>+n.getAttribute('x')===t.x&&+n.getAttribute('y')===t.y);
        if(!screw||!wire){aligned=false;continue;}const a=new DOMPoint(local.x,local.y).matrixTransform(svgLocalMatrix(screw)),b=new DOMPoint(t.x,t.y).matrixTransform(svgLocalMatrix(wire));aligned&&=Math.hypot(a.x-b.x,a.y-b.y)<.04;}
      const cover=SCENE_PARTS.get('terminal-cover').querySelector('[data-tb-clear-cover]');covered&&=!!cover&&cover.closest('[data-project-support]').dataset.projectSupport==='device-'+i.id;
    }return{cells,aligned,covered,state:state===JSON.stringify({...S,elapsed:0}),terms:terms===JSON.stringify(TERMS)};
  });
  assert.equal(result.cells,40);for(const[k,v]of Object.entries(result))if(k!=='cells')assert.equal(v,true,k);
});

test('real iXP2 rear housing has recessed aligned power terminals and stays frontal on the robot as the camera moves',async()=>{
  await fullState();await page.evaluate(()=>{hideHome();S.finished=true;S.opBack=true;S.tool='wire';UI.carry=null;buildTerms();renderAll();});
  const initial=await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS)}));
  const result=await page.evaluate(()=>{
    const root=gWorld.querySelector('[data-depth-object="hmi"]'),ports=[...root.querySelectorAll('[data-hmi-port]')].map(n=>n.dataset.hmiPort),usb=root.querySelectorAll('[data-hmi-usb-socket]').length;
    let aligned=true,inverse=true,recessed=true,edge=true;
    for(const sign of [-1,1])for(const vertical of [-160,160]){
      UI.cam={x:OPW.x+OP.w/2+sign*210-450,y:OPW.y+OP.h/2+vertical-350,w:900,h:700};applyCam();
      for(const key of ['+','-','FG']){const t=TERM['OP.HMI.'+key],p={x:t.x-OPW.x,y:t.y-OPW.y},screw=root.querySelector(`use[x="${F(p.x)}"][y="${F(p.y)}"]`),wire=[...gWorld.querySelectorAll('[data-project-at] use')].find(n=>+n.getAttribute('x')===t.x&&+n.getAttribute('y')===t.y);
        const a=new DOMPoint(p.x,p.y).matrixTransform(svgLocalMatrix(screw)),q=projectWorkPoint(t),picked=unprojectWorkPoint(q);aligned&&=Math.hypot(a.x-q.x,a.y-q.y)<.04;
        if(wire){const b=new DOMPoint(t.x,t.y).matrixTransform(svgLocalMatrix(wire));aligned&&=Math.hypot(a.x-b.x,a.y-b.y)<.04;}
        inverse&&=Math.hypot(t.x-picked.x,t.y-picked.y)<.04;recessed&&=projectionBinding(t.x,t.y).r.z===38;
      }
      const wall=root.querySelector('[data-hmi-connector-wall]').closest('[data-housing-cap-bottom]');edge&&=wall.closest('[data-housing-cap]').getAttribute('display')==='none';
    }
    return{ports,usb,aligned,inverse,recessed,edge,features:['[data-hmi-vent-panel]','[data-hmi-battery-cover]','[data-hmi-cf-bay]','[data-hmi-rating-plate]'].every(q=>!!root.querySelector(q)),text:root.textContent};
  });
  assert.deepEqual(result.ports,['serial','lan1','lan2','usb','hdmi','audio']);assert.equal(result.usb,2);
  for(const key of ['aligned','inverse','recessed','edge','features'])assert.equal(result[key],true,key);
  assert.match(result.text,/iXP2-0800D/);assert.doesNotMatch(result.text,/ASU/);
  assert.deepEqual(await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS)})),initial);
  const t=await page.evaluate(()=>({x:TERM['OP.HMI.+'].x,y:TERM['OP.HMI.+'].y}));await clickWorld(t.x,t.y);
  assert.equal(await page.evaluate(()=>UI.pending),'OP.HMI.+');
  assert.deepEqual(await page.evaluate(()=>Object.entries(getChecks().res).filter(([,r])=>!r.ok).map(([id])=>id)),[]);
});

test('fixed upper-left light distinguishes raised lever edges from recessed ports and keeps its direction during camera movement',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    hideHome();S.finished=true;renderAll();const servo=SCENE_PARTS.get('servo'),before=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS);
    const lever=servo.querySelector('rect[fill="url(#gOrangeLever)"]').closest('[data-shape-depth]'),port=servo.querySelector('rect[fill="#03090c"]').closest('[data-shape-depth]');
    const edgeHit=(g,which,where)=>{const r=[...g.children].find(n=>n.tagName==='rect'&&n.getAttribute('fill')!=='#08151d'),x=+r.getAttribute('x'),y=+r.getAttribute('y'),w=+r.getAttribute('width'),h=+r.getAttribute('height');return g.querySelector('.edge-'+which).isPointInFill(new DOMPoint(x+w/2,where==='top'?y+.1:y+h-.1));};
    const volume=edgeHit(lever,'bright','top')&&edgeHit(lever,'dark','bottom')&&edgeHit(port,'dark','top')&&edgeHit(port,'bright','bottom');
    const r=reliefNodes.find(r=>r.kind==='servo'),nodes=[...r.sideLight.children],face=servo.querySelector('.surface-top > .edge-light')||servo.querySelector('.edge-light'),faceBefore=face.innerHTML;let direction=true;
    for(const sign of [-1,1]){UI.cam={x:380+sign*260-450,y:300-350,w:900,h:700};applyCam();const[x,y,w,h]=r.box,dx=+r.node.dataset.sideX,p=new DOMPoint((dx>0?x+w:x)+dx/2,y+h/2);
      direction&&=nodes[sign>0?3:1].isPointInFill(p)&&!nodes[sign>0?1:3].isPointInFill(p);
    }
    return{volume,direction,fixed:faceBefore===face.innerHTML,reused:nodes.every(n=>n.isConnected),state:before===JSON.stringify({...S,elapsed:0}),terms:terms===JSON.stringify(TERMS),pointer:getComputedStyle(r.sideLight).pointerEvents};
  });
  for(const[k,v]of Object.entries(result))assert.equal(v,k==='pointer'?'none':true,k);
});

test('ducts and both rail lengths receive tape on the desk and mount on the floor face up with undo',async()=>{
  for(const type of ['duct','ch500','ch575']){
    const target=await page.evaluate(type=>{setMode('free',newState(false));hideHome();S.marginSide='L';S.stage=1;UI.trayOpen.add('fr');renderAll();const r=type==='duct'?SLOT.d1:ROWS.find(r=>r.ch===type);return type==='duct'?{x:r.x+r.w/2,y:r.y+r.h/2,slot:r.id}:{x:300,y:r.cy,slot:r.rail};},type);
    const stock=await page.evaluate(()=>({x:ROOM.deskPanelX+380-ROOM_X,y:roomTop('desk')+250-ROOM_Y}));
    const atStock=async()=>{await page.evaluate(p=>fitTo({x:p.x-400,y:p.y-140,w:800,h:300}),stock);await clickWorld(stock.x,stock.y);};
    const atSlot=async()=>{await page.evaluate(()=>fitPanel());await clickWorld(target.x,target.y);};
    await page.locator(`[data-key="${type}"]`).click();await atStock();if(await page.evaluate(()=>!!UI.carry))await page.locator(`[data-key="${type}"]`).click();
    const id=await page.evaluate(()=>S.floor.at(-1).pid);assert.equal(await page.locator('#gWorld [data-frame-face="back"]').count(),1);
    await page.locator('[data-tool="hand"]').click();await atStock();await atSlot();assert.equal(await page.evaluate(id=>S.fr[id].stuck,id),false);
    await atStock();await page.locator('[data-tool="tape"]').click();await atStock();assert.equal(await page.evaluate(id=>S.fr[id].taped,id),true);
    await page.evaluate(()=>save());await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();
    assert.equal(await page.locator('#gWorld [data-frame-tape="back"]').count(),1);
    await page.locator('[data-tool="hand"]').click();await atStock();await atSlot();assert.equal(await page.evaluate(id=>S.fr[id].slot,id),target.slot);assert.equal(await page.evaluate(id=>S.fr[id].stuck,id),true);
    assert.equal(await page.locator('#gWorld [data-frame-face="back"]').count(),0);await page.evaluate(()=>undo());assert.equal(await page.evaluate(id=>S.fr[id].stuck,id),false);await page.evaluate(()=>undo());assert.equal(await page.locator('#gWorld [data-frame-tape="back"]').count(),1);
  }
});

test('broken duct junctions stay visibly open through undo and reload',async()=>{
  await fullState();
  const junctions=await page.evaluate(()=>{hideHome();positionPanel(0,0);S.guide=false;S.tool='hand';S.dbreak={};S.wires=[];S.helical=0;for(const[,q]of frList())q.covered=false;renderAll();return JUNC;});
  const capArea=id=>page.evaluate(id=>{
    const j=JUNC.find(j=>j.id===id),r=frRect(frList().find(([,q])=>q.slot===j.v)[1]);
    return ductToothRects(r).reduce((n,a)=>n+Math.max(0,Math.min(a.x+a.w,j.x+j.w)-Math.max(a.x,j.x))*Math.max(0,Math.min(a.y+a.h,j.y+j.h)-Math.max(a.y,j.y)),0);
  },id);
  for(const j of junctions){
    assert.ok(await capArea(j.id)>0,'unbroken wall has teeth');
    await page.evaluate(j=>fitTo({x:j.x-55,y:j.y-40,w:150,h:120}),j);
    await clickWorld(j.x+j.w/2,j.y+j.h/2);
    assert.equal(await page.evaluate(id=>S.dbreak[id],j.id),true,j.id);
    assert.equal(await capArea(j.id),0,'broken wall must not be repainted above wires');
    assert.ok(await page.locator(`[data-duct-teeth="${j.v}"] path`).getAttribute('d'),'remaining wall stays visible');
  }
  await page.evaluate(()=>undo());assert.ok(await capArea(junctions.at(-1).id)>0,'undo restores the teeth');
  await page.evaluate(()=>{showHome();save();});await page.reload();await page.waitForFunction(()=>window.SIM);
  for(const j of junctions.slice(0,-1))assert.equal(await capArea(j.id),0,'saved opening stays open');
});

test('rear housings meet their real body bounds and device sides have no detached outline',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.opBack=true;renderAll();const root=SCENE_PARTS.get('op-back'),boxes=[...root.querySelectorAll('[data-relief]')].map(n=>n.dataset.relief.split(',').map(Number));
    const missing=[];for(const[hid,k]of Object.entries(S.op.dev)){const[hx,y]=OP.holes[hid],x=OP.w-hx,b=OP_KIND[k]==='lamp'?[x-12,y-12,24,24]:[x-14,y-13,28,26];if(!boxes.some(a=>b.every((v,i)=>v===a[i])&&a[5]===OPW.x&&a[6]===OPW.y))missing.push(hid);}
    const g=hmiGeom(),hmi=boxes.some(a=>[g.x0,g.y0,g.w,g.h].every((v,i)=>v===a[i]));
    const detached=[];for(const c of [{x:-180,y:-100,w:800,h:600},{x:700,y:200,w:800,h:600}]){UI.cam=c;applyCam();for(const r of reliefNodes){if(['metal','duct','cover','stopper'].includes(r.kind))continue;if(getComputedStyle(r.sideX).stroke!=='none'||getComputedStyle(r.sideY).stroke!=='none')detached.push(r.kind);}}
    return{missing,hmi,detached,duplicate:document.querySelectorAll('[data-housing-finish]').length};
  });
  assert.deepEqual(result.missing,[]);assert.equal(result.hmi,true);assert.deepEqual(result.detached,[]);assert.equal(result.duplicate,0);
});

test('unplugged mains cannot energize a fully wired circuit; physical plug and outlet clicks restore supply',async()=>{
  await fullState();await page.evaluate(()=>{hideHome();S.tool='hand';fitTo({x:powerPlaced().x-230,y:powerPlaced().y-100,w:340,h:200});renderTools();});
  const power=()=>page.evaluate(()=>evalOnce(staticLinks(S.wires),newSim(),{...LIVE.inp,mcb:true,cab:S.cables,fuses:fuseState(),plug:plugMap(),leads:convLeads()}).acOn);
  assert.equal(await power(),true);const outlet=await page.evaluate(()=>S.cables.outlet);
  await focusPoint(outlet);await clickWorld(outlet.x,outlet.y);assert.equal(await power(),false);
  const plug=await page.evaluate(()=>{const p=powerPlaced();return{x:p.x+82,y:p.y+20};});
  await focusPoint(plug);await clickWorld(plug.x,plug.y);await focusPoint(outlet);await clickWorld(outlet.x,outlet.y);assert.equal(await power(),true);await page.evaluate(()=>closeModal());
  await focusPoint(outlet);await clickWorld(outlet.x,outlet.y);await page.evaluate(()=>save());await page.reload({waitUntil:'domcontentloaded'});await page.waitForFunction(()=>window.SIM);assert.equal(await power(),false);
});

test('wire dressing accepts a position beneath a duct tooth and keeps covered ducts blocked',async()=>{
  await fullState();const point=await page.evaluate(()=>{
    hideHome();for(const [,q]of frList())q.covered=false;
    const w=S.wires.find(dressable),T=TERM[w.a],d=SLOT[T.duct],wl=termWall(T),x=d.x+Math.round((exitX(T)-d.x)/10)*10+2,y=wl==='t'?d.y+3:d.y+d.h-3;
    delete w.ha;delete w.tk;UI.dsel=[{w,e:'a'}];S.tool='dress';renderAll();fitTo({x:x-65,y:y-60,w:180,h:150});return{x,y,a:w.a,b:w.b};
  });
  await clickWorld(point.x,point.y);
  const result=await page.evaluate(({a,b})=>{const w=S.wires.find(w=>w.a===a&&w.b===b);return{hole:w.ha,x:w.ha&&holeOf(w.ha).x,teeth:!!SCENE_PARTS.get('duct-teeth')?.childElementCount};},point);
  assert.ok(result.hole);assert.ok(Math.abs(result.x-point.x)<.1);assert.equal(result.teeth,true);
  await page.evaluate(({a,b})=>{const w=S.wires.find(w=>w.a===a&&w.b===b);delete w.ha;UI.dsel=[{w,e:'a'}];for(const[,q]of frList())q.covered=true;renderAll();},point);
  await clickWorld(point.x,point.y);assert.equal(await page.evaluate(({a,b})=>!!S.wires.find(w=>w.a===a&&w.b===b).ha,point),false);
});

test('cached wire projections match the original coordinates through views, covers and rewiring',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;
    // Independent reference: the original per-vertex lookup and arithmetic.
    const reference=art=>{const m=art.matrix,det=m.a*m.d-m.b*m.c||1;
      return art.commands.map(c=>{const v=[...c.v];for(let k=c.cmd==='A'?5:0;k<v.length;k+=2){const x=v[k],y=v[k+1],wx=m.a*x+m.c*y+m.e,wy=m.b*x+m.d*y+m.f,p=projectWorkPoint({x:wx,y:wy},true),dx=p.x-wx,dy=p.y-wy;v[k]=F(x+(m.d*dx-m.c*dy)/det);v[k+1]=F(y+(-m.b*dx+m.a*dy)/det);}return c.cmd+v.join(' ');}).join('');};
    const fixture={matrix:new DOMMatrix([.87,.12,-.18,.93,70,100]),commands:projectionCommands('M10 20Q50 40 80 30C100 50 140 60 160 80A12 8 35 1 0 200 100L250 150Z')};
    let checked=0,matched=true;
    for(let variant=0;variant<3;variant++){
      if(variant===1){S.opBack=false;S.smpsLid={t:true,b:true};S.tbCover=true;}
      if(variant===2){S.opBack=true;S.tbCover=false;S.wires=S.wires.filter(w=>pairKey(w.a,w.b)!==pairKey('R3.5','PLC.N'));S.fr.D4.covered=false;}
      buildTerms();renderAll();
      for(const [x,y,w,h]of [[-210,-160,1300,976],[150,180,1300,976],[0,-20,800,700]]){
        UI.cam={x,y,w,h};applyCam(svg.getBoundingClientRect());PROJECTION.bindings.clear();
        for(const art of [...PROJECTION.paths.filter((_,i)=>i%17===0),fixture]){matched&&=projectedPath(art)===reference(art);checked++;}
      }
    }
    return{checked,matched,graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });
  assert.ok(result.checked>180);assert.equal(result.matched,true);assert.equal(result.graphics,true);
});

test('full graphics reuse vertex bindings and unchanged scene preparation without camera layout reads',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;UI.cam={x:-200,y:-150,w:1300,h:976};renderAll();const rect=svg.getBoundingClientRect();applyCam(rect);
    const before=JSON.stringify(S),terms=JSON.stringify(TERMS),nodes=[...gWorld.querySelectorAll('*')],lights=gWorld.querySelectorAll('.edge-light,.side-light').length;
    let inPath=false,searches=0,prepares=0,reads=0;const a=projectedPath,b=projectionBinding,c=prepareProjection,d=Object.getOwnPropertyDescriptor(Element.prototype,'clientWidth');
    projectedPath=(...args)=>{inPath=true;try{return a(...args);}finally{inPath=false;}};
    projectionBinding=(...args)=>{if(inPath)searches++;return b(...args);};prepareProjection=(...args)=>{prepares++;return c(...args);};
    Object.defineProperty(svg,'clientWidth',{configurable:true,get(){reads++;return d.get.call(this);}});
    try{
      for(let i=0;i<8;i++){UI.cam.x+=25;UI.cam.y-=8;applyCam();}
      for(let i=0;i<3;i++)renderWorld(false);
      return{searches,prepares,reads,retained:nodes.every(n=>n.isConnected)&&nodes.length===gWorld.querySelectorAll('*').length,
        state:before===JSON.stringify(S),terms:terms===JSON.stringify(TERMS),graphics:GRAPHICS_KEYS.every(k=>SET[k]),lightsPreserved:lights>0&&lights===gWorld.querySelectorAll('.edge-light,.side-light').length};
    }finally{projectedPath=a;projectionBinding=b;prepareProjection=c;delete svg.clientWidth;}
  });
  assert.deepEqual(result,{searches:0,prepares:0,reads:0,retained:true,state:true,terms:true,graphics:true,lightsPreserved:true});
});

test('offscreen wire paths defer projection and refresh before returning into view at full quality',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;UI.cam={x:-100,y:-100,w:1800,h:1300};renderAll();applyCam(svg.getBoundingClientRect());
    const before=JSON.stringify(S),terms=JSON.stringify(TERMS),nodes=[...gWorld.querySelectorAll('*')];
    const art=PROJECTION.paths.find(a=>a.plan?.bounds&&a.plan.keys.some(k=>{const r=PROJECTION.byKey.get(k);return r&&r.world.x>=0&&r.world.x<760&&r.box[4]>20;})&&a.plan.bounds[0]>100&&a.plan.bounds[0]<700&&a.plan.bounds[2]-a.plan.bounds[0]<200);
    if(!art)return{found:false};const d=art.node.getAttribute('d'),b=art.plan.bounds;
    UI.cam={x:2600,y:1600,w:500,h:600};applyCam();
    const skipped=PROJECTION.culledPaths>0&&art.node.getAttribute('d')===d;
    UI.cam={x:b[0]-400,y:b[1]-200,w:500,h:600};applyCam();
    const fresh=art.node.getAttribute('d')===projectedPath(art),changed=art.node.getAttribute('d')!==d;
    const arc={commands:projectionCommands('M900 100A1 300 45 1 0 1200 110'),matrix:new DOMMatrix()};projectedPath(arc);
    return{found:true,skipped,fresh,changed,arcConservative:arc.plan.bounds===null,retained:nodes.length===gWorld.querySelectorAll('*').length&&nodes.every(n=>n.isConnected),
      state:before===JSON.stringify(S),terms:terms===JSON.stringify(TERMS),graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });assert.deepEqual(result,{found:true,skipped:true,fresh:true,changed:true,arcConservative:true,retained:true,state:true,terms:true,graphics:true});
});

test('stationary full-quality scenes do not rewrite SVG attributes and camera pans reuse fixed shadows',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;UI.cam={x:-200,y:-150,w:1300,h:976};renderAll();applyCam(svg.getBoundingClientRect());
    const shadows=new Set(reliefNodes.map(r=>r.shadow)),before=[...shadows].map(n=>n.getAttribute('d')),observer=new MutationObserver(()=>{});
    observer.observe(gWorld,{attributes:true,subtree:true});
    for(let i=0;i<8;i++)applyCam();for(let i=0;i<3;i++)renderWorld(false);
    const stationaryWrites=observer.takeRecords().length;
    for(let i=0;i<6;i++){UI.cam.x+=25;UI.cam.y-=8;applyCam();}
    const records=observer.takeRecords(),shadowWrites=records.filter(r=>shadows.has(r.target)&&r.attributeName==='d').length;
    observer.disconnect();return{stationaryWrites,shadowWrites,moved:records.length>0,sameShadows:before.every((d,i)=>d===[...shadows][i].getAttribute('d')),graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });assert.deepEqual(result,{stationaryWrites:0,shadowWrites:0,moved:true,sameShadows:true,graphics:true});
});

test('adding a wire reuses mounted model geometry and preserves the full projection result',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;UI.cam={x:-200,y:-150,w:1300,h:976};renderAll();applyCam(svg.getBoundingClientRect());
    const models=new Set(PROJECTION.models),wire=S.wires.at(-1),original=svgLocalMatrix,prepare=prepareProjection;let inPrepare=false,reads=0;
    prepareProjection=(...args)=>{inPrepare=true;try{return prepare(...args);}finally{inPrepare=false;}};svgLocalMatrix=(...args)=>{if(inPrepare)reads++;return original(...args);};
    let removedReads,addedReads;
    try{S.wires.pop();buildTerms();renderAll();removedReads=reads;reads=0;S.wires.push(wire);buildTerms();renderAll();addedReads=reads;}
    finally{svgLocalMatrix=original;prepareProjection=prepare;}
    const retained=PROJECTION.models.every(r=>models.has(r)),paths=PROJECTION.paths.map(a=>[a.node,a.node.getAttribute('d')]),terms=JSON.stringify(TERMS);
    for(const r of reliefNodes)delete r.matrix;PROJECTION.models=[];prepareProjection();reliefView='';updateRelief();
    const reference=paths.every(([node,d])=>node.getAttribute('d')===d)&&terms===JSON.stringify(TERMS);
    const dev=S.inst.find(i=>i.type==='smps'),key='device-'+dev.id,x=PROJECTION.owners.get(key).world.x;dev.x+=4;buildTerms();renderAll();
    return{removedReads,addedReads,retained,reference,moved:Math.abs(PROJECTION.owners.get(key).world.x-x-4)<.01,graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });
  assert.ok(result.removedReads<60);assert.ok(result.addedReads<60);
  for(const key of ['retained','reference','moved','graphics'])assert.equal(result[key],true,key);
});

test('wire pointer motion retains guide and label nodes and does not remeasure their geometry',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;S.wires=S.wires.slice(0,40);buildTerms();renderAll();setTool('wire');UI.overBoard=true;UI.pending='PLC.N';UI.pointer={x:330,y:250};renderOver();
    const roots=[gOver.querySelector('[data-overlay-part="guide"]'),gOver.querySelector('[data-overlay-part="labels"]')],nodes=roots.flatMap(r=>[...r.querySelectorAll('*')]),saved=new Set(nodes);
    const tool=gOver.querySelector('[data-overlay-part="tool"]'),cursor=tool.firstChild,bbox=SVGGraphicsElement.prototype.getBBox;let reads=0;
    SVGGraphicsElement.prototype.getBBox=function(...args){if(saved.has(this))reads++;return bbox.apply(this,args);};
    try{for(let i=0;i<12;i++){UI.pointer={x:330+i,y:250+i*.1};renderOver();}}
    finally{SVGGraphicsElement.prototype.getBBox=bbox;}
    const retained=nodes.length>0&&nodes.every(n=>n.isConnected),counts=roots.map(r=>r.querySelectorAll('*').length),cursorMoves=tool.firstChild!==cursor;
    const oldText=roots[1].textContent;S.tbLabels[0]='새번호';buildTerms();renderAll();
    return{reads,retained,counts,cursorMoves,labelUpdated:roots[1].textContent!==oldText&&roots[1].textContent.includes('새번호'),graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });assert.equal(result.reads,0);assert.equal(result.retained,true);assert.ok(result.counts.every(n=>n>0));assert.equal(result.cursorMoves,true);assert.equal(result.labelUpdated,true);assert.equal(result.graphics,true);
});

test('wire edits keep unchanged tray thumbnails and toolbar mounted and refresh changed preview labels',async()=>{
  await fullState();
  const result=await page.evaluate(()=>{
    S.finished=true;S.guide=false;setTool('wire');renderAll();
    const thumb=document.querySelector('#tray [data-key="tb"] svg'),button=document.querySelector('#tools [data-tool="wire"]');
    const item=thumb.closest('button'),empty=item.classList.contains('empty')&&item.getAttribute('aria-disabled')==='true';
    S.wires.pop();buildTerms();renderAll();
    const retained=thumb===document.querySelector('#tray [data-key="tb"] svg')&&button===document.querySelector('#tools [data-tool="wire"]');
    S.tbLabels[0]='프리뷰';buildTerms();renderAll();
    const fresh=document.querySelector('#tray [data-key="tb"] svg'),labelsUpdated=fresh!==thumb&&fresh.textContent.includes('프리뷰');
    const expected=trayThumb({kind:'dev',key:'tb'});TRAY_THUMBS.clear();
    const cacheMatchesFresh=expected===trayThumb({kind:'dev',key:'tb'});
    UI.carry={kind:'dev',key:'tb',count:1};renderTray();const held=document.querySelector('#tray [data-key="tb"]');
    return{retained,labelsUpdated,cacheMatchesFresh,empty,heldEnabled:held.classList.contains('held')&&!held.hasAttribute('aria-disabled'),graphics:GRAPHICS_KEYS.every(k=>SET[k])};
  });assert.deepEqual(result,{retained:true,labelsUpdated:true,cacheMatchesFresh:true,empty:true,heldEnabled:true,graphics:true});
});

test('camera movement preserves model terminals, wiring, score and SVG nodes while projecting height',async()=>{
  await fullState();await page.evaluate(()=>hideHome());
  const result=await page.evaluate(()=>{
    const state=JSON.stringify({...S,elapsed:0}),terms=JSON.stringify(TERMS),score=scoreSheet().total,w=S.wires[0],path=wirePts(w,0),node=SCENE_PARTS.get('stoppers');
    const part=reliefNodes.find(r=>r.kind==='stopper'),{x,y,w:width,h:height}=projectionReference(part.world),cam={...UI.cam};
    UI.cam={...cam,x:x+width/2-250-cam.w/2};applyCam();const left=Number(part.node.dataset.sideX),leftPath=part.profile.getAttribute('transform');
    UI.cam={...cam,x:x+width/2+250-cam.w/2};applyCam();const right=Number(part.node.dataset.sideX),rightPath=part.profile.getAttribute('transform');
    return{left,right,changed:leftPath!==rightPath,shallow:reliefNodes.every(r=>Math.abs(Number(r.node.dataset.sideX))<=r.box[4]*.09+.011),state:state===JSON.stringify({...S,elapsed:0}),terms:terms===JSON.stringify(TERMS),score:score===scoreSheet().total,path:path===wirePts(w,0),node:node===SCENE_PARTS.get('stoppers'),pointer:part.node.getAttribute('pointer-events'),iframe:document.querySelectorAll('iframe,canvas').length};
  });
  assert.ok(result.left<0);assert.ok(result.right>0);
  for(const key of ['changed','shallow','state','terms','score','path','node'])assert.equal(result[key],true,key);
  assert.equal(result.pointer,'none');assert.equal(result.iframe,0);assert.equal(await page.locator('[data-home="preview25"]').count(),0);
});

test('UA-52 stopper has a white label and plastic side profile and installs through the existing top-view coordinates',async()=>{
  await fullState();const p=await page.evaluate(()=>{
    hideHome();LIVE.inp.mcb=false;S.tool='stopper';renderTools();
    const s=S.stoppers[0],cy=ROW[RAIL_ROW[s.rail]].cy;
    fitTo({x:s.x-55,y:cy-75,w:160,h:150});return{x:s.x+STOPPER_W/2,y:cy,n:S.stoppers.length};
  });
  const art=await page.evaluate(()=>{
    const r=reliefNodes.find(r=>r.kind==='stopper'),model=gWorld.querySelector('[data-stopper-model="UA-52"]');
    return{width:r.box[2],length:r.box[3],height:r.box[4],screws:model.querySelectorAll('use').length,label:!!model.querySelector('rect[fill="#fffef6"]'),profile:r.profile.textContent.includes('UA-52')};
  });
  assert.deepEqual(art,{width:8,length:45,height:30,screws:0,label:true,profile:true});
  await clickWorld(p.x,p.y);assert.equal(await page.evaluate(()=>S.stoppers.length),p.n-1);
  await clickWorld(p.x,p.y);assert.equal(await page.evaluate(()=>S.stoppers.length),p.n);assert.equal(await page.evaluate(()=>groupEnds().every(e=>e.ok)),true);
});

test('graphics effects switch independently and restore without changing the circuit or work',async()=>{
  await fullState();await page.evaluate(()=>showSettings());
  const snapshot=()=>page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS),score:scoreSheet().total,undo:undoStack.length}));
  const before=await snapshot();
  const count=selector=>page.locator('#gWorld '+selector).count();
  assert.ok(await count('.wire-shine')>0);
  await page.locator('[data-set="wireShine"]').uncheck();assert.equal(await count('.wire-shine'),0);assert.ok(await count('.edge-light')>0);
  await page.locator('[data-set="wireShine"]').check();assert.ok(await count('.wire-shine')>0);
  await page.locator('[data-set="shadows"]').uncheck();assert.equal(await count('.effect-shadow'),0);
  assert.equal(await page.evaluate(()=>reliefNodes.every(r=>r.shadow.getAttribute('display')==='none'&&!r.shadow.getAttribute('d'))),true);
  assert.ok(await count('.edge-light')>0);assert.ok(await count('.housing-side-art')>0);
  await page.locator('[data-set="lighting"]').uncheck();assert.equal(await count('.edge-light,.side-light'),0);
  await page.locator('[data-set="sideDetail"]').uncheck();assert.equal(await count('.housing-side-art,.relief-detail,.buzzer-side-slots'),0);
  assert.ok(await count('.relief-x[d]')>0);
  await page.locator('[data-set="materials"]').uncheck();
  assert.equal(await page.evaluate(()=>[...gWorld.querySelectorAll('[fill],[stroke]')].some(n=>/url\(#(?:g|pBrush|pSteelFine|pZinc|pHMIGrain|pCopperTurns)/.test((n.getAttribute('fill')||'')+(n.getAttribute('stroke')||'')))),false);
  assert.equal(await page.locator('#scr circle[fill*="url("]').count(),0);
  await page.locator('[data-set="animations"]').uncheck();assert.equal(await page.evaluate(()=>document.body.classList.contains('gfx-no-animations')),true);
  await page.locator('[data-act="graphics-high"]').click();
  assert.equal(await page.evaluate(()=>GRAPHICS_KEYS.every(k=>SET[k]===true)),true);
  assert.ok(await count('.wire-shine')>0);assert.ok(await count('.edge-light')>0);assert.ok(await count('.housing-side-art')>0);
  assert.equal(await page.locator('#scr circle[fill*="url("]').count(),1);
  assert.deepEqual(await snapshot(),before);
});

test('all graphics off skips projection work, preserves wiring clicks and survives restart on narrow screens',async()=>{
  await fullState();await page.evaluate(()=>showSettings());
  const before=await page.evaluate(()=>({nodes:gWorld.querySelectorAll('*').length,state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS),score:scoreSheet().total}));
  await page.locator('[data-act="graphics-low"]').click();
  const low=await page.evaluate(()=>({nodes:gWorld.querySelectorAll('*').length,state:JSON.stringify({...S,elapsed:0}),terms:JSON.stringify(TERMS),score:scoreSheet().total,
    allOff:GRAPHICS_KEYS.every(k=>SET[k]===false),primitives:reliefNodes.reduce((n,r)=>n+r.node.children.length,0),paths:PROJECTION.paths.length,models:PROJECTION.models.length,over:PROJECTION.over.length}));
  assert.ok(low.nodes<before.nodes*.85);assert.equal(low.state,before.state);assert.equal(low.terms,before.terms);assert.equal(low.score,30);
  assert.equal(low.allOff,true);assert.equal(low.primitives,0);assert.equal(low.paths,0);assert.equal(low.models,0);assert.equal(low.over,0);
  const calls=await page.evaluate(()=>{
    let faces=0,paths=0,order=0;const a=updateSurfaceProjection,b=projectedPath,c=updateDepthOrder;
    updateSurfaceProjection=(...args)=>{faces++;return a(...args);};projectedPath=(...args)=>{paths++;return b(...args);};updateDepthOrder=(...args)=>{order++;return c(...args);};
    try{UI.cam.x+=180;UI.cam.y-=60;applyCam();return{faces,paths,order};}finally{updateSurfaceProjection=a;projectedPath=b;updateDepthOrder=c;}
  });assert.deepEqual(calls,{faces:0,paths:0,order:0});
  await page.locator('[data-act="close"]').click();
  const points=await page.evaluate(()=>{
    frList().find(([,q])=>q.slot==='d1')[1].covered=false;
    const a='R3.5',b='PLC.N';S.wires=S.wires.filter(w=>pairKey(w.a,w.b)!==pairKey(a,b));renderAll();setTool('wire');fitTo({x:70,y:80,w:520,h:360});
    return [TERM[a],TERM[b]].map(({x,y})=>({x,y}));
  });
  for(const p of points)await clickWorld(p.x,p.y);
  assert.equal(await page.evaluate(()=>S.plcLid.b),false,'clicking the closed PLC cover opens it in flat mode');
  await clickWorld(points[1].x,points[1].y);
  assert.equal(await page.evaluate(()=>S.wires.some(w=>pairKey(w.a,w.b)===pairKey('R3.5','PLC.N'))),true);
  await page.evaluate(()=>{frList().find(([,q])=>q.slot==='d1')[1].covered=true;renderAll();});
  assert.equal(await page.evaluate(()=>scoreSheet().total),30);
  await page.evaluate(()=>{showHome();save();});await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>GRAPHICS_KEYS.every(k=>SET[k]===false)),true);
  await page.setViewportSize({width:390,height:844});await page.locator('[data-home="set"]').click();
  const bounds=await page.locator('.graphics-presets').boundingBox();assert.ok(bounds.x>=0&&bounds.x+bounds.width<=390);
  assert.equal(await page.locator('[data-set="relief"]').isChecked(),false);
  await page.locator('[data-act="set-reset"]').click();assert.equal(await page.evaluate(()=>GRAPHICS_KEYS.every(k=>SET[k]===true)),true);
  assert.ok(await page.locator('#gWorld .edge-light').count()>0);assert.equal(await page.evaluate(()=>scoreSheet().total),30);
});

test('subtle relief setting persists and changes no work or grading',async()=>{
  await fullState();await page.evaluate(()=>{hideHome();showSettings();});
  const before=await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),score:scoreSheet().total}));
  await page.locator('[data-set="relief"]').uncheck();
  assert.equal(await page.evaluate(()=>reliefNodes.every(r=>r.node.getAttribute('display')==='none')),true);
  assert.deepEqual(await page.evaluate(()=>({state:JSON.stringify({...S,elapsed:0}),score:scoreSheet().total})),before);
  await page.reload({waitUntil:'domcontentloaded'});await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>SET.relief),false);
  await page.locator('[data-home="set"]').click();await page.locator('[data-set="relief"]').check();
  assert.equal(await page.evaluate(()=>reliefNodes.every(r=>!r.node.hasAttribute('display'))),true);
});

test('relay live diagram follows actual coil and all four contact poles through PB1 toggle', async () => {
  await fullState();
  await page.evaluate(() => { const d = deviceCatalog().find(d=>d.name==='R3'); openDevicePanel(d.key); LIVE.inp.mcb=true; liveStep(0); });
  let state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='R3')));
  assert.equal(state.coil,false); assert.deepEqual(state.contacts.map(c=>[c.com,c.closed]),[['9','1'],['10','2'],['11','3'],['12','4']]);
  await page.evaluate(() => { liveDown('pb1'); liveRelease(); });
  state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='R3')));
  assert.equal(state.coil,true); assert.deepEqual(state.contacts.map(c=>[c.com,c.closed]),[['9','5'],['10','6'],['11','7'],['12','8']]);
  assert.match(await page.locator('#deviceLive').textContent(), /신호를 받아 길이 바뀌었어요/);
  assert.match(await page.locator('#deviceLive svg').getAttribute('aria-label'), /작동할 때 길이 이어짐/);
  await page.locator('#deviceDetails summary').click();
  await page.locator('#deviceAdvancedLive svg').waitFor();
  assert.match(await page.locator('#deviceAdvancedLive').textContent(), /9–5 닫힘/);
  await page.evaluate(() => { liveDown('pb1'); liveRelease(); });
  assert.match(await page.locator('#deviceLive').textContent(), /신호를 기다리고 있어요/);
  assert.match(await page.locator('#deviceLive svg').getAttribute('aria-label'), /평소 길이 이어짐/);
  assert.match(await page.locator('#deviceAdvancedLive').textContent(), /9–1 닫힘/);
});

test('timer separates instantaneous contacts, delayed contacts, countdown, and power-off reset', async () => {
  await fullState();
  await page.evaluate(() => { openDevicePanel(deviceCatalog().find(d=>d.name==='T1').key); LIVE.inp.mcb=true; LIVE.inp.ss='M'; LIVE.pack=CONV.s1; liveStep(0); });
  let state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='T1')));
  assert.equal(state.coil,true); assert.equal(state.waiting,true);
  assert.deepEqual(state.contacts.map(c=>[c.com,c.closed]),[['1','3'],['8','5']]);
  await page.evaluate(() => liveStep(.5));
  state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='T1')));
  assert.equal(state.remaining,1.5); assert.match(await page.locator('#deviceLive').textContent(), /남은 1.5초/);
  await page.evaluate(() => liveStep(1.5));
  state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='T1')));
  assert.equal(state.out,true); assert.deepEqual(state.contacts.map(c=>[c.com,c.closed]),[['1','3'],['8','6']]);
  assert.match(await page.locator('#deviceLive').textContent(), /기다리기가 끝났어요/);
  await page.evaluate(() => { LIVE.inp.mcb=false; liveStep(0); });
  state = await page.evaluate(() => deviceContactState(deviceCatalog().find(d=>d.name==='T1')));
  assert.equal(state.coil,false); assert.equal(state.out,false); assert.equal(state.elapsed,0);
  assert.deepEqual(state.contacts.map(c=>[c.com,c.closed]),[['1',null],['8','5']]);
  assert.match(await page.locator('#deviceLive').textContent(), /신호를 기다리고 있어요/);
});

test('displayed contact pairs agree with the circuit solver for every fitted and socket state', async () => {
  await fullState();
  const mismatches = await page.evaluate(() => {
    const bad=[];
    for (const name of [...RELAYS,...TIMERS]) for (const fitted of [false,true]) for (const on of [false,true]) for (const out of [false,true]) {
      const d=deviceCatalog().find(d=>d.name===name); S.plug[d.id]=fitted;
      LIVE.st.rel[name]=on;
      if(d.type==='timer') LIVE.st.tim[name]={on, out, el:out?2:0};
      const v=deviceContactState(d);
      const r=evalOnce([],LIVE.st,{...LIVE.inp,plug:plugMap(),leads:{},fuses:{},cab:{power:false}});
      for(const c of v.contacts) for(const target of [c.a,c.b].filter(Boolean)) {
        const joined=r.f(name+'.'+c.com)===r.f(name+'.'+target);
        if(joined !== (c.closed===target)) bad.push({name,fitted,on,out,com:c.com,target});
      }
    }
    return bad;
  });
  assert.deepEqual(mismatches,[]);
});

test('unplugged relay and timer show no closed socket contacts', async () => {
  await fullState();
  for (const name of ['R1','T1']) {
    await page.evaluate(name => { const d=deviceCatalog().find(d=>d.name===name); S.plug[d.id]=false; liveStep(0); openDevicePanel(d.key); renderOver(); },name);
    assert.match(await page.locator('#deviceLive').textContent(),/아직 꽂지 않았어요/);
    await page.locator('#deviceDetails summary').click();
  await page.locator('#deviceAdvancedLive svg').waitFor();
    assert.equal(await page.locator('#deviceAdvancedLive .contact-closed').count(),0);
    const state=await page.evaluate(name=>deviceContactState(deviceCatalog().find(d=>d.name===name)),name);
    assert.equal(state.coil,false); assert.ok(state.contacts.every(c=>c.closed===null));
  }
});

test('inspect tool opens a device by clicking its body and does not toggle MCB or remove hardware', async () => {
  await fullState(); await page.evaluate(()=>fitPanel());
  await page.locator('[data-tool="inspect"]').click();
  const before=await page.evaluate(()=>JSON.stringify({inst:S.inst,plug:S.plug,wires:S.wires}));
  const pos=await page.evaluate(()=>{const i=S.inst.find(i=>i.type==='mcb');return{x:i.x+17,y:devY(i)+41}});
  await clickWorld(pos.x,pos.y);
  assert.equal(await page.locator('#devicePanel').isVisible(),true);
  assert.match(await page.locator('#deviceTitle').textContent(),/MCB/);
  assert.equal(await page.evaluate(()=>LIVE.inp.mcb),false);
  const relay=await page.evaluate(()=>{const d=deviceCatalog().find(d=>d.name==='R1');return{x:d.box.x+15,y:d.box.y+37}});
  // Close the panel so the second click reaches the work board.
  await page.locator('#deviceClose').click(); await clickWorld(relay.x,relay.y);
  assert.match(await page.locator('#deviceTitle').textContent(),/R1/);
  assert.equal(await page.evaluate(()=>JSON.stringify({inst:S.inst,plug:S.plug,wires:S.wires})),before);
  assert.equal(await page.evaluate(()=>UI.carry),null);
});

test('all installed devices expose their terminal map and supported live state', async () => {
  await fullState();
  const items=await page.evaluate(()=>deviceCatalog().map(d=>({key:d.key,name:d.name,rows:deviceTerminalRows(d).length})));
  assert.ok(items.length>25);
  for (const d of items) {
    await page.evaluate(key=>openDevicePanel(key),d.key);
    assert.equal(await page.locator('#devicePins tbody tr').count(),d.rows,d.name);
    assert.ok((await page.locator('#deviceTitle').textContent()).startsWith(d.name),d.name);
    assert.equal(await page.locator('#deviceLive').isVisible(),true,d.name);
  }
  await page.evaluate(()=>openDevicePanel(deviceCatalog().find(d=>d.type==='fuse').key));
  assert.match(await page.locator('#deviceLive').textContent(),/퓨즈 2개가 정상이에요/);
  await page.evaluate(()=>{const d=deviceCatalog().find(d=>d.type==='fuse');S.fuses[d.id][0]='f5x';liveStep(0)});
  assert.match(await page.locator('#deviceLive').textContent(),/퓨즈가 끊어졌어요/);
});

test('board contact overlay is removed and device inspector remains available after exam submission', async () => {
  await fullState();
  // A legacy saved preference must not bring the deleted overlay back.
  await page.evaluate(()=>{SET.contacts=true;setSave();save();});
  await page.reload(); await page.waitForFunction(()=>window.SIM);
  await page.locator('[data-home="free"]').click();
  assert.equal(await page.locator('#btnContacts, #contactMarks').count(),0);
  await page.locator('#btnSet').click();
  assert.equal(await page.locator('[data-set="contacts"]').count(),0);
  await page.keyboard.press('Escape');
  await page.evaluate(()=>{liveDown('mcb');liveDown('pb1');liveRelease();});
  assert.equal(await page.locator('#contactMarks').count(),0);
  await page.evaluate(()=>{const st=pClone(S);st.exam={on:true};setMode('exam',st);openDevicePanel('inst:i7');});
  assert.equal(await page.locator('[data-tool="inspect"]').count(),0);
  assert.equal(await page.locator('#devicePanel').isHidden(),true);
  await page.evaluate(()=>{S.exam.on=false;S.exam.done=true;renderAll();openDevicePanel(deviceCatalog().find(d=>d.name==='R1').key);});
  assert.equal(await page.locator('#devicePanel').isVisible(),true);
  assert.equal(await page.locator('#btnContacts, #contactMarks').count(),0);
});

test('device panel fits mobile screen and closes with Escape and mode changes', async () => {
  await page.setViewportSize({width:390,height:844});await fullState();
  await page.evaluate(()=>openDevicePanel(deviceCatalog().find(d=>d.name==='T1').key));
  const b=await page.locator('#devicePanel').boundingBox();assert.ok(b.x>=0 && b.x+b.width<=390);
  await page.locator('#deviceSelect').selectOption('op:hmi');assert.match(await page.locator('#deviceTitle').textContent(),/HMI/);
  await page.locator('#deviceSelect').press('Escape');assert.equal(await page.locator('#devicePanel').isHidden(),true);
  await page.evaluate(()=>{openDevicePanel(deviceCatalog().find(d=>d.name==='R1').key);showHome();});
  assert.equal(await page.locator('#devicePanel').isHidden(),true);
});

test('beginner guide introduces the job and current state while hiding pin jargon for every device', async () => {
  await fullState();
  const keys=await page.evaluate(()=>deviceCatalog().map(d=>d.key));
  for(const key of keys) {
    await page.evaluate(key=>openDevicePanel(key),key);
    assert.ok((await page.locator('#devicePurpose').textContent()).length>10,key);
    assert.ok((await page.locator('#deviceLive .device-now strong').textContent()).length>3,key);
    assert.equal(await page.locator('#deviceDetails').getAttribute('open'),null,key);
    assert.equal(await page.locator('#devicePins').isVisible(),false,key);
    assert.equal(await page.locator('#deviceSpec').isVisible(),false,key);
    const basic=await page.locator('#deviceLive').innerText();
    assert.doesNotMatch(basic,/COM|NC|NO|코일|a접점|b접점|순시접점|한시접점/,key);
  }
});

test('timer lesson shows three steps and progress corresponding to actual wait time', async () => {
  await fullState();
  await page.evaluate(()=>{openDevicePanel(deviceCatalog().find(d=>d.name==='T1').key);LIVE.inp.mcb=true;LIVE.inp.ss='M';LIVE.pack=CONV.s1;liveStep(0);liveStep(.5)});
  assert.match(await page.locator('#deviceLive .timer-steps .current').innerText(),/시간 기다리기/);
  assert.equal(await page.locator('#deviceLive progress').getAttribute('max'),'2');
  assert.equal(await page.locator('#deviceLive progress').getAttribute('value'),'0.5');
  await page.evaluate(()=>liveStep(1.5));
  assert.match(await page.locator('#deviceLive .timer-steps .current').innerText(),/스위치 바꾸기/);
  assert.equal(await page.locator('#deviceLive progress').getAttribute('value'),'2');
  await page.evaluate(()=>{LIVE.inp.mcb=false;liveStep(0)});
  assert.match(await page.locator('#deviceLive .timer-steps .current').innerText(),/신호 받기/);
  assert.equal(await page.locator('#deviceLive progress').getAttribute('value'),'0');
});

test('beginner guide stays readable in narrow dark screen and details remain optional', async () => {
  await page.setViewportSize({width:360,height:800});await page.emulateMedia({colorScheme:'dark'});await fullState();
  await page.evaluate(()=>openDevicePanel(deviceCatalog().find(d=>d.name==='R3').key));
  const b=await page.locator('#devicePanel').boundingBox();assert.ok(b.x>=0&&b.x+b.width<=360);
  assert.equal(await page.locator('#devicePanel').evaluate(el=>el.scrollWidth<=el.clientWidth),true);
  assert.equal(await page.locator('#deviceLive svg').isVisible(),true);
  await page.locator('#deviceDetails summary').click();
  await page.locator('#deviceAdvancedLive svg').waitFor();
  assert.equal(await page.locator('#devicePins').isVisible(),true);
  assert.match(await page.locator('#deviceAdvancedLive').textContent(),/9–1 닫힘/);
  await page.locator('#deviceSelect').selectOption('op:hmi');
  assert.equal(await page.locator('#deviceDetails').getAttribute('open'),null);
  assert.match(await page.locator('#devicePurpose').textContent(),/터치패널/);
});

async function remapTB(map) {
  await page.evaluate(map => {
    const remap = id => id.replace(/^TB\.(\d+)\./, (_, n) => `TB.${map[n] || n}.`);
    S.wires = S.wires.map(w=>({...w,a:remap(w.a),b:remap(w.b)}));
    S.convLeads = Object.fromEntries(Object.entries(S.convLeads).map(([k,t])=>[k,remap(t)]));
    S.cables = {...S.cables,powerLeads:Object.fromEntries(Object.entries(powerLeadMap(S.cables)).map(([k,t])=>[k,remap(t)]))};
    S.tbLabels = Array.from({length:TB_N},(_,i)=>tbLabel(i+1));
    const old=[...S.tbLabels];for(let n=1;n<=TB_N;n++) S.tbLabels[(map[n]||n)-1]=old[n-1];
    buildTerms();renderAll();
  }, map);
}
async function functionalResults() {
  return page.evaluate(()=>({
    checks:Object.entries(getChecks().res).filter(([,v])=>!v.ok).map(([k])=>k),
    judge:Object.entries(getJudge().res).filter(([,v])=>!v.ok).map(([k])=>k),
    operationPoints:scoreSheet().rows.filter(r=>r.no&&r.no.startsWith('2-')).reduce((n,r)=>n+r.got,0)
  }));
}

test('moving S+ one terminal left works in actual live operation and both functional inspections', async () => {
  await fullState();await remapTB({'18':19,'19':18});
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
  const live=await page.evaluate(()=>{LIVE.inp.mcb=true;LIVE.inp.ss='M';LIVE.pack=CONV.s1;liveStep(0);for(let n=0;n<41;n++)liveStep(.05);return{forward:LIVE.out.FR,lamp:LIVE.out.GL,lead:S.convLeads['S+']}});
  assert.equal(live.forward,true);assert.equal(live.lamp,true);assert.equal(live.lead,'TB.18.b');
});

test('reversing all 40 terminal positions including power inputs preserves electrical behavior', async () => {
  await fullState();await remapTB(Object.fromEntries(Array.from({length:40},(_,i)=>[i+1,40-i])));
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
  assert.deepEqual(await page.evaluate(()=>powerTerms(S.cables)),['TB.40.b','TB.39.b']);
  assert.equal(await page.evaluate(()=>mixesACDC('SMPS.G2','TB.1.t')),false,'former power terminal can now carry a DC signal');
  assert.equal(await page.evaluate(()=>mixesACDC('SMPS.G2','TB.40.t')),true,'actual power input is still AC');
});

test('changing labels cannot rescue a disconnected sensor supply and changing leads invalidates cached checks', async () => {
  await fullState();const before=await functionalResults();assert.deepEqual(before.checks,[]);
  await page.evaluate(()=>{S.tbLabels[17]='S+';S.tbLabels[18]='';S.convLeads['S+']='TB.18.b';buildTerms()});
  const broken=await functionalResults();assert.ok(broken.checks.length>0);assert.ok(broken.judge.length>0);assert.ok(broken.operationPoints<18);
  await page.evaluate(()=>{S.convLeads['S+']='TB.19.b'});
  assert.deepEqual(await functionalResults(),before);
});

test('swapping relay roles and timer roles is accepted when actual behavior is equivalent', async () => {
  await fullState();
  await page.evaluate(()=>{
    const remap=id=>id.replace(/^(R3|R6|T1|T3)\./,(_,d)=>({R3:'R6',R6:'R3',T1:'T3',T3:'T1'})[d]+'.');
    S.wires=S.wires.map(w=>({...w,a:remap(w.a),b:remap(w.b)}));
    const nm=names(),t1=S.inst.find(i=>nm[i.id]==='T1'),t3=S.inst.find(i=>nm[i.id]==='T3');
    [S.tset[t1.id],S.tset[t3.id]]=[S.tset[t3.id],S.tset[t1.id]];buildTerms();renderAll();
  });
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
});

test('terminal labels edit, clear, escape HTML, update search and survive save/reload without rewiring', async () => {
  await fullState();const before=await page.evaluate(()=>JSON.stringify({w:S.wires,l:S.convLeads,c:S.cables,j:judgeKey()}));
  await page.locator('#btnTBLabels').click();
  await page.locator('[data-tb-label="18"]').fill('내 센서 +');await page.locator('[data-tb-label="19"]').fill('');
  await page.locator('[data-tb-label="20"]').fill('<img src=x>');
  await page.locator('[data-act="tb-label-save"]').click();
  assert.equal(await page.evaluate(()=>JSON.stringify({w:S.wires,l:S.convLeads,c:S.cables,j:judgeKey()})),before);
  assert.equal(await page.evaluate(()=>TERM['TB.18.t'].lab),'내 센서 +');
  assert.equal(await page.evaluate(()=>TERM['TB.19.t'].lab),'');
  assert.equal(await page.evaluate(()=>searchTerms('내 센서').length),2);
  assert.equal(await page.locator('#gWorld img').count(),0);
  await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>tbLabel(18)),'내 센서 +');assert.equal(await page.evaluate(()=>tbLabel(19)),'');
});

test('label tool opens the physical white terminal label and cancel leaves data untouched', async () => {
  await fullState();await page.evaluate(()=>{setTool('label');fitPanel()});
  const p=await page.evaluate(()=>{const i=tbInst();return{x:tbTermX(i,18),y:devY(i)+21}});
  await clickWorld(p.x,p.y);assert.equal(await page.locator('[data-tb-label="18"]').isVisible(),true);
  await page.locator('[data-tb-label="18"]').fill('취소할 글씨');await page.keyboard.press('Escape');
  assert.equal(await page.evaluate(()=>tbLabel(18)), '');
});

test('power cable is placed on the desk and its three colored leads connect individually', async () => {
  await fullState();for(const id of ['togTray','togSide'])if(await page.locator('#'+id).getAttribute('aria-expanded')==='true')await page.locator('#'+id).click();await page.waitForTimeout(380);await page.evaluate(()=>{S.cables={power:false};S.tbCover=false;LIVE.inp.mcb=false;UI.carry={kind:'cable',key:'power',from:'tray',count:1};buildTerms();renderAll();fitTo({x:POWER_POS.x-230,y:POWER_POS.y-150,w:340,h:250});});
  const floorPoint=await page.evaluate(()=>({...POWER_POS}));await clickWorld(floorPoint.x,floorPoint.y);
  assert.deepEqual(await page.evaluate(()=>S.cables.powerLeads),{});
  assert.equal(await page.evaluate(()=>S.cables.power),false);
  assert.equal(await page.evaluate(()=>UI.carry),null);
  for(const [k,n] of [['R',1],['T',2],['E',3]]) {
    const p=await page.evaluate(({k,n})=>({a:powerLeadEnd(k),b:TERM[`TB.${n}.b`]}),{k,n});
    await page.evaluate(p=>fitTo({x:p.a.x-100,y:p.a.y-90,w:220,h:180}),p);await clickWorld(p.a.x,p.a.y);
    await page.evaluate(()=>fitPanel());await clickWorld(p.b.x,p.b.y);
    assert.equal(await page.evaluate(k=>powerLeadMap(S.cables)[k],k),`TB.${n}.b`);
    assert.equal(await page.evaluate(()=>S.cables.power),k==='E');
  }
  assert.deepEqual(await page.evaluate(()=>powerLeadMap(S.cables)),{R:'TB.1.b',T:'TB.2.b',E:'TB.3.b'});
  await page.evaluate(()=>{S.cables.outlet={...OUTLET_POS};S.cables.plugged=true;commit();});
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
  const colors=await page.locator('[data-power-lead]').evaluateAll(a=>a.map(n=>n.getAttribute('stroke')));
  assert.deepEqual(colors,['#925523','#287be0','#21a65a']);
});

test('inspection equipment can be placed by pointer on bare floor or wood and retain connections, score and saved positions',async()=>{
  for(const wood of [false,true]){
    await fullState();
    for(const id of ['togTray','togSide'])if(await page.locator('#'+id).getAttribute('aria-expanded')==='true')await page.locator('#'+id).click();
    await page.waitForTimeout(380);
    const target=await page.evaluate(wood=>{
      S.conveyor=null;S.convLeads={};S.cables={power:false};S.tbCover=false;LIVE.inp.mcb=false;S.tool='hand';
      S.wood=wood?{x:380-ROOM_X,y:300-ROOM_Y}:null;buildTerms();renderAll();
      return{conv:{x:380-ROOM_X,y:280-ROOM_Y},power:{x:180-ROOM_X,y:110-ROOM_Y}};
    },wood);
    await page.evaluate(()=>trayTap('conveyor'));await focusPoint(target.conv);await clickWorld(target.conv.x,target.conv.y);
    assert.equal(await page.evaluate(()=>UI.carry),null);assert.equal(await page.evaluate(()=>!!S.conveyor),true);
    await page.evaluate(()=>trayTap('power'));await focusPoint(target.power);await clickWorld(target.power.x,target.power.y);
    assert.equal(await page.evaluate(()=>UI.carry),null);
    const placed=await page.evaluate(()=>{
      const bounds=[...conveyorBounds(S.conveyor),powerBounds(powerPlaced())],r=S.wood&&prepRect('wood',S.wood);
      return{floor:bounds.every(b=>rectOnSurface(b,'floor')),wood:!!r&&bounds.every(b=>b.x>=r.x&&b.y>=r.y&&b.x+b.w<=r.x+r.w&&b.y+b.h<=r.y+r.h),conv:{...S.conveyor},power:{...powerPlaced()}};
    });
    assert.equal(placed.floor,true);assert.equal(placed.wood,wood);
    await page.evaluate(()=>{for(const[k,,,t]of POWER_LEADS)connectPowerLead('PWR.'+k,t);for(const[k,t]of Object.entries(CV_REF))connectLead('CV.'+k,t);S.tool='hand';renderTools();});
    const plug=await page.evaluate(()=>{const p=powerPlaced();return{x:p.x+82,y:p.y+20};});
    await focusPoint(plug);await clickWorld(plug.x,plug.y);
    const socket=await page.evaluate(()=>powerStripSocket(0));await focusPoint(socket);await clickWorld(socket.x,socket.y);
    assert.equal(await page.evaluate(()=>S.cables.plugged),true);
    assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
    await page.evaluate(()=>{trayTap('tbcover');const r=tbRect();drop({x:r.x+r.w/2,y:r.y+r.h/2});takeJudge();save();});
    assert.equal(await page.evaluate(()=>judgeRan()),true);assert.equal(await page.evaluate(()=>scoreSheet().total),30);
    await page.reload();await page.waitForFunction(()=>window.SIM);await page.locator('[data-home="free"]').click();await page.evaluate(()=>{clearInterval(LIVE.timer);});
    assert.deepEqual(await page.evaluate(()=>({conv:S.conveyor,power:powerPlaced()})),{conv:placed.conv,power:placed.power});
    assert.equal(await page.evaluate(()=>judgeRan()),true);assert.equal(await page.evaluate(()=>scoreSheet().total),30);
  }
});

test('inspection placement still rejects collisions, surface edges and robot areas without consuming carried stock',async()=>{
  const result=await page.evaluate(()=>{
    setMode('free',newState(false));positionPanel(ROOM.deskPanelX,ROOM.deskPanelY);S.finished=true;
    const local=(x,y)=>({x:x-ROOM_X,y:y-ROOM_Y});
    const blocked=[];
    for(const[kind,key]of [['cable','power'],['conveyor','conveyor']]){
      for(const p of [local(300,roomTop('desk')+250),local(700,-35),local(roomRight('floor')-10,300),local(380,ROOM.top),local(ROOM.robotLeft+500,300),local(ROOM.robotTopLeft+500,roomTop('robotTop')+300)]){
        UI.carry={kind,key,count:1};const before=JSON.stringify([S.cables,S.conveyor]);drop(p);
        blocked.push(before===JSON.stringify([S.cables,S.conveyor])&&UI.carry?.key===key&&UI.carry.count===1);UI.carry=null;
      }
    }
    const p=local(380,280);S.conveyor={x:p.x-CONV.L/2,y:p.y-CVW.bw/2};
    UI.carry={kind:'cable',key:'power',count:1};drop(p);const collision=!powerPlaced()&&UI.carry?.key==='power';UI.carry=null;S.conveyor=null;
    S.cables={power:false,powerPlaced:local(180,110),powerLeads:{}};
    UI.carry={kind:'conveyor',key:'conveyor',count:1};const overlap=local(380,150);drop(overlap);
    return{blocked,collision,otherCollision:!S.conveyor&&UI.carry?.key==='conveyor',preview:ghost(overlap).includes('opacity="0.45"')};
  });
  assert.equal(result.blocked.length,12);assert.ok(result.blocked.every(Boolean),JSON.stringify(result));
  assert.equal(result.collision,true);assert.equal(result.otherCollision,true);assert.equal(result.preview,true);
});

test('alternative wire list is informational and never marks a nonexample pair wrong', async () => {
  await fullState();await remapTB({'18':19,'19':18});
  await page.locator('#btnWires').click();
  assert.equal(await page.locator('.wl li.bad').count(),0);
  assert.doesNotMatch(await page.locator('#modalCard').textContent(),/정답 배선에 없|예시 배선에 없/);
});

test('legacy saves without custom labels or source endpoints retain the original wiring', async () => {
  await fullState();await page.evaluate(()=>{delete S.tbLabels;S.cables={...CAB_ALL};delete S.cables.powerLeads;save()});
  await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>tbLabel(19)),'S+');
  assert.deepEqual(await page.evaluate(()=>powerTerms(S.cables)),['TB.1.b','TB.2.b']);
  assert.deepEqual((await functionalResults()).checks,[]);
});

test('custom labels support undo and actual AC short detection follows the moved source', async () => {
  await fullState();await page.locator('#btnTBLabels').click();await page.locator('[data-tb-label="18"]').fill('사용자 이름');
  await page.waitForTimeout(60); // Delayed modal autofocus must not steal the edited field.
  assert.equal(await page.locator('[data-tb-label="18"]').evaluate(el=>el===document.activeElement),true);
  await page.locator('[data-act="tb-label-save"]').click();
  assert.equal(await page.evaluate(()=>tbLabel(18)),'사용자 이름');
  await page.evaluate(()=>{closeModal();undo()});assert.equal(await page.evaluate(()=>tbLabel(18)),'');
  await remapTB({'1':39,'39':1,'2':40,'40':2});
  const r=await page.evaluate(()=>{
    const wires=[...S.wires,{a:'TB.39.t',b:'TB.40.t'}];
    return evalOnce(staticLinks(wires),newSim(),{...LIVE.inp,mcb:false,cab:S.cables,fuses:fuseState(),leads:convLeads(),plug:plugMap()}).acShort;
  });
  assert.equal(r,true);
});

test('power leads reject reversed phases, ground on live circuits and duplicate terminals', async () => {
  await fullState();const r=await page.evaluate(()=>{
    S.cables={power:false,powerPlaced:{...POWER_POS},powerLeads:{}};S.tbCover=false;LIVE.inp.mcb=false;buildTerms();
    const rejected=[];
    for(const [k,t] of [['R','TB.2.b'],['T','TB.1.b'],['E','TB.1.b'],['E','TB.5.b'],['R','TB.7.b'],['R','TB.1.t']]){connectPowerLead('PWR.'+k,t);rejected.push(Object.keys(S.cables.powerLeads).length===0);}
    connectPowerLead('PWR.R','TB.1.b');connectPowerLead('PWR.T','TB.1.b');
    return {rejected,leads:powerLeadMap(S.cables),on:S.cables.power};
  });
  assert.deepEqual(r,{rejected:[true,true,true,true,true,true],leads:{R:'TB.1.b'},on:false});
});

test('lamp wires enter from the left with parallel ferrules, including tied and bundled layouts', async () => {
  await fullState();
  const result = await page.evaluate(() => {
    const failures=[];let checked=0;
    for(const helical of [0,1,2]) for(const tied of [false,true]) {
      const ties=S.ties;S.helical=helical;if(!tied)S.ties=[];buildTerms();
      for(const [i,w] of S.wires.entries()) for(const end of ['a','b']) {
        const t=TERM[w[end]];if(!t?.entrySide)continue;
        const points=wirePts(w,i), p=end==='a'?points:[...points].reverse(), first=p[0];
        const next=p.find(q=>Math.hypot(q[0]-first[0],q[1]-first[1])>.5);
        if(!next || next[0]>=first[0] || Math.abs(next[1]-first[1])>1e-6 || Math.abs(first[0]-t.x)>1e-6 || !p.every(q=>q.every(Number.isFinite))) failures.push({helical,tied,id:t.id});
        let length=0;
        for(let k=1;k<p.length;k++) {length+=Math.hypot(p[k][0]-p[k-1][0],p[k][1]-p[k-1][1]);if(length<OP_LAMP_LEAD-1e-6 && Math.abs(p[k][1]-first[1])>1e-6)failures.push({helical,tied,id:t.id,bentAtPin:true});}
        checked++;
      }
      S.ties=ties;
    }
    const offsets=TERMS.filter(t=>t.entrySide&&S.wires.filter(w=>w.a===t.id||w.b===t.id).length===2).map(t=>S.wires.filter(w=>w.a===t.id||w.b===t.id).map(w=>{const p=basePts(w,S.wires.indexOf(w));return(w.a===t.id?p[0]:p.at(-1))[1]-t.y}));
    return{failures,checked,offsets};
  });
  assert.deepEqual(result.failures,[]);assert.ok(result.checked>=60);
  assert.ok(result.offsets.length>0);for(const ys of result.offsets)assert.ok(Math.min(...ys)<0&&Math.max(...ys)>0,'two wires stack vertically beside the same screw');
});

test('new lamp entry geometry preserves wiring, grading, and front/rear terminal mirroring', async () => {
  await fullState();
  const before=await page.evaluate(()=>JSON.stringify(S.wires));
  const rear=await functionalResults();assert.deepEqual(rear,{checks:[],judge:[],operationPoints:18});
  await page.evaluate(()=>{S.opBack=false;buildTerms();renderAll()});
  const flipped=await page.evaluate(()=>{
    const front=opFrontTerms(),id='OP.GL.+',w=S.wires.find(w=>w.a===id||w.b===id),points=basePts(w,S.wires.indexOf(w),front),p=w.a===id?points:[...points].reverse();
    return{side:front[id].entrySide,dx:p[1][0]-p[0][0],dy:p[1][1]-p[0][1]};
  });
  assert.equal(flipped.side,1);assert.ok(flipped.dx>0);assert.equal(flipped.dy,0);
  await page.reload();await page.waitForFunction(()=>window.SIM);
  // Persist through the ordinary save flow, without any geometry stored in wire data.
  await fullState();await page.evaluate(()=>save());await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.equal(await page.evaluate(()=>JSON.stringify(S.wires)),before);
  assert.deepEqual(await functionalResults(),rear);
});

test('pointer bursts draw once per animation frame and keep the final pointer position', async () => {
  await fullState();
  const r=await page.evaluate(async()=>{
    const original=renderOver;let calls=0;renderOver=(...args)=>{calls++;return original(...args)};
    const box=svg.getBoundingClientRect();
    for(let i=0;i<80;i++)svg.dispatchEvent(new PointerEvent('pointermove',{clientX:box.left+40+i,clientY:box.top+50,pointerId:1,pointerType:'mouse',bubbles:true}));
    const before=calls;await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
    const pointer={...UI.pointer};renderOver=original;
    return{before,calls,pointer,expected:toWorkWorld(box.left+119,box.top+50)};
  });
  assert.equal(r.before,0);assert.equal(r.calls,1);assert.deepEqual(r.pointer,r.expected);
});

test('unchanged pointer overlays retain SVG nodes and reuse wire geometry', async () => {
  await fullState();
  const result=await page.evaluate(async()=>{
    UI.overBoard=true;UI.pointer={x:2000,y:2000};renderOver();
    const node=gOver.firstChild,original=calculateBasePts;let calculations=0,mutations=0;
    calculateBasePts=(...args)=>{calculations++;return original(...args)};
    const observer=new MutationObserver(records=>mutations+=records.length);observer.observe(gOver,{childList:true});
    for(let i=0;i<30;i++)renderOver();
    await new Promise(resolve=>setTimeout(resolve,0));observer.disconnect();calculateBasePts=original;
    return{calculations,mutations,same:node===gOver.firstChild};
  });
  assert.deepEqual(result,{calculations:0,mutations:0,same:true});
});

test('cached wire paths refresh after rewiring, undo, and tie movement', async () => {
  await fullState();
  const r=await page.evaluate(()=>{
    const before=JSON.stringify(S.wires),w=S.wires.find(w=>w.a==='TB.14.b'&&w.b==='OP.GL.+'),i=S.wires.indexOf(w),old=wirePts(w,i);
    snap();w.a='TB.18.b';commit();const moved=wirePts(w,i);
    const changed=JSON.stringify(old)!==JSON.stringify(moved),nearNew=Math.abs(moved[0][0]-TERM['TB.18.b'].x)<4;
    undo();const restored=JSON.stringify(S.wires)===before;
    const t=S.ties[0];tieToNew(t);const g0=tieGeo(t),linked=S.wires.find(w=>w.a===t.ws[0].a&&w.b===t.ws[0].b),j=S.wires.indexOf(linked),p0=JSON.stringify(wirePts(linked,j));
    let reason='';for(const delta of [[3,0],[-3,0],[0,3],[0,-3]]) {
      reason=tieDrag({t,c0:{...t.c},p0:{x:0,y:0},rank:g0.rank},{x:delta[0],y:delta[1]});if(!reason)break;
    }
    renderWorld();const tieMoved=p0!==JSON.stringify(wirePts(linked,j));
    return{changed,nearNew,restored,reason,tieMoved};
  });
  assert.deepEqual(r,{changed:true,nearNew:true,restored:true,reason:'',tieMoved:true});
});

test('optimized polyline projection matches exhaustive segment search', async () => {
  await fullState();
  const diff=await page.evaluate(()=>{
    const reference=(pts,p)=>{let best=null,bd=Infinity,acc=0;for(let k=1;k<pts.length;k++){const a=pts[k-1],b=pts[k],dx=b[0]-a[0],dy=b[1]-a[1],l=Math.hypot(dx,dy),t=l?clamp(((p.x-a[0])*dx+(p.y-a[1])*dy)/(l*l),0,1):0,x=a[0]+t*dx,y=a[1]+t*dy,d=Math.hypot(p.x-x,p.y-y);if(d<bd){bd=d;best={x,y,dist:d,s:acc+t*l}}acc+=l;}return best};
    const failures=[];let count=0;
    const paths=[[[0,0],[0,0],[10,0],[10,10]],...S.wires.filter((_,i)=>i%4===0).map(w=>wirePts(w,S.wires.indexOf(w)))];
    for(const pts of paths)for(let i=0;i<20;i++) {
      const p={x:(i*173.43+19)%1250,y:(i*97.37+53)%1050},a=reference(pts,p),b=projOn(pts,p);count++;
      if(['x','y','s','dist'].some(k=>Math.abs(a[k]-b[k])>1e-6))failures.push({p,a,b});
    }
    return{count,failures};
  });
  assert.ok(diff.count>500);assert.deepEqual(diff.failures,[]);
});

test('pointer cancel clears a pending selection rectangle without a stale next-frame draw', async () => {
  await fullState();
  const r=await page.evaluate(async()=>{
    const b=svg.getBoundingClientRect();S.tool='dress';UI.overBoard=true;UI.gesture={type:'dbox',moved:true,p0:toWorld(b.left+20,b.top+20)};
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:b.left+80,clientY:b.top+80,pointerId:1,pointerType:'mouse',bubbles:true}));
    svg.dispatchEvent(new PointerEvent('pointercancel',{pointerId:1,pointerType:'mouse',bubbles:true}));
    // A legitimate ResizeObserver update can change projection transforms after the hint bar changes height.
    const draft=()=>gOver.querySelectorAll('[data-dress-selection]').length;
    const before=draft();await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
    return{gesture:UI.gesture,pending:overlayFrame,stable:before===0&&draft()===0&&UI.dboxEnd===null};
  });
  assert.deepEqual(r,{gesture:null,pending:0,stable:true});
});

test('side-entry lamp connections approach directly without a vertical reversal near the pin', async () => {
  await fullState();
  const result=await page.evaluate(()=>{
    const failed=[];let checked=0;
    for(const helical of [1,2]) {
      S.helical=helical;buildTerms();
      for(const [i,w] of S.wires.entries())for(const end of ['a','b']) {
        const t=TERM[w[end]],other=TERM[w[end==='a'?'b':'a']];
        if(!t?.entrySide || t.k!=='+' || other.entrySide)continue;
        const pts=calculateBasePts(w,i),p=(end==='a'?pts:[...pts].reverse()).slice(0,16),direction=Math.sign(p.at(-1)[1]-p[0][1]);
        let reversed=false;for(let k=1;k<p.length;k++)if((p[k][1]-p[k-1][1])*direction < -1e-6)reversed=true;
        if(reversed)failed.push({helical,id:t.id,wire:[w.a,w.b]});checked++;
      }
    }
    return{failed,checked};
  });
  assert.ok(result.checked>=10);assert.deepEqual(result.failed,[]);
});

test('older lamp ties migrate onto the new route once, including a save viewed from the front', async () => {
  const fixture=require('./fixtures/lamp-ties-2.5.2.json');
  for(const back of [true,false]) {
    await fullState();
    const result=await page.evaluate(({fixture,back})=>{
      const st=pClone(S);st.ties=pClone(fixture.ties);delete st.lampRouteV;delete st.roomV;st.opBack=back;
      const wires=JSON.stringify(st.wires);setMode('free',st);effects();buildTerms();
      const first=JSON.stringify(S.ties),score=scoreSheet().total;fixState();
      return{ties:nTies(),cut:nTieCut(),score,view:S.opBack,unchangedWires:wires===JSON.stringify(S.wires),stable:first===JSON.stringify(S.ties),version:S.lampRouteV};
    },{fixture,back});
    assert.deepEqual(result,{ties:12,cut:12,score:30,view:back,unchangedWires:true,stable:true,version:1});
  }
});








test('helical covering pins wires while ties move exposed tails in either endpoint direction', async () => {
  for(const phase of ['partial','wrapped','duct'])for(const reverse of [false,true]) {
    await fullState();
    const result=await page.evaluate(({phase,reverse})=>{
      S.helical=phase==='duct'?2:phase==='wrapped'?1:0;S.hcov=phase==='partial'?.5:0;UI.hcovLive=null;
      S.hgath=S.wires.filter(isExtWire).map(w=>pairKey(w.a,w.b));S.ties=[];
      if(reverse)S.wires=S.wires.map(w=>isExtWire(w)?{...w,a:w.b,b:w.a}:w);
      buildTerms();invalidateWireGeometry();
      const wires=JSON.stringify(S.wires),ws=S.wires.filter(isExtWire).slice(0,2);
      const paths=ws.map(w=>{const i=S.wires.indexOf(w),p=basePts(w,i);return {w,i,p,L:pathLen(p),fixed:wireFixedRanges(w,i,p)[0]};});
      for(const which of ['op','panel']) {
        const anchors=paths.map(o=>{
          const side=(which==='op')===opStart(o.w)?'before':'after';
          const edge=side==='before'?o.fixed[0]:o.fixed[1],room=side==='before'?edge:o.L-edge;
          if(room<65)return null;
          const s=edge+(side==='before'?-35:35),a=ptAtS(o.p,s);
          return {a:o.w.a,b:o.w.b,f:s/o.L,x:a.x,y:a.y};
        });
        if(anchors.some(a=>!a))continue;
        S.ties.push({ws:anchors,state:'cut',c:{x:anchors.reduce((s,a)=>s+a.x,0)/2+25,y:anchors.reduce((s,a)=>s+a.y,0)/2+15},u:{x:1,y:0}});
      }
      invalidateWireGeometry();let drift=0,moved=0,seams=0;
      for(const o of paths) {
        const pts=wirePts(o.w,o.i);let s=0;
        for(let k=0;k<o.p.length;k++) {
          if(k)s+=Math.hypot(o.p[k][0]-o.p[k-1][0],o.p[k][1]-o.p[k-1][1]);
          if(s>=o.fixed[0] && s<=o.fixed[1])drift=Math.max(drift,projOn(pts,{x:o.p[k][0],y:o.p[k][1]}).dist);
        }
        for(const edge of o.fixed)seams=Math.max(seams,projOn(pts,ptAtS(o.p,edge)).dist);
        for(const p of pts)moved=Math.max(moved,projOn(o.p,{x:p[0],y:p[1]}).dist);
      }
      return {drift,moved,seams,ties:S.ties.length,unchanged:JSON.stringify(S.wires)===wires};
    },{phase,reverse});
    assert.ok(result.ties>0,`${phase}: exercise a tie`);
    assert.ok(result.drift<1e-6,`${phase}, reversed=${reverse}: band drift ${result.drift}`);
    assert.ok(result.seams<1e-6,`${phase}: unchanged band exit`);
    assert.ok(result.moved>5,`${phase}: uncovered tail still moves`);
    assert.equal(result.unchanged,true);
  }
});

test('middle-button pan batches camera writes, reuses geometry and preserves the final position', async()=>{
  await fullState();await page.evaluate(()=>{hideHome();const r=svg.getBoundingClientRect(),a=roomArea('desk');UI.cam={x:a.x-ROOM_X+300,y:a.y-ROOM_Y+150,w:600,h:600*r.height/r.width};applyCam(r);});
  const b=await page.locator('#board').boundingBox(),x=b.x+b.width/2,y=b.y+100;
  await page.mouse.move(x,y);await page.mouse.down({button:'middle'});
  const r=await page.evaluate(async({x,y})=>{
    const snapshot=()=>JSON.stringify({...S,elapsed:0}); // The running work clock is allowed to advance while panning.
    const cam0={...UI.gesture.cam0},before=snapshot(),world=gWorld.firstChild;
    let writes=0,reads=0;const set=svg.setAttribute.bind(svg),get=svg.getBoundingClientRect.bind(svg);
    svg.setAttribute=(key,...a)=>{if(key==='viewBox')writes++;return set(key,...a);};
    svg.getBoundingClientRect=(...a)=>{reads++;return get(...a);};
    for(let n=1;n<=80;n++)svg.dispatchEvent(new PointerEvent('pointermove',{clientX:x+n,clientY:y+n/2,pointerId:1,pointerType:'mouse',buttons:4,bubbles:true}));
    const beforeFrame=writes,readBurst=reads,pending=!!cameraFrame;
    await new Promise(done=>requestAnimationFrame(done));
    const afterFrame=writes,unchangedWorld=world===gWorld.firstChild;
    // Release before the following frame: flush the final input synchronously.
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:x+90,clientY:y+50,pointerId:1,pointerType:'mouse',buttons:4,bubbles:true}));
    const rect=UI.gesture.rect,expected={x:cam0.x-90/rect.width*cam0.w,y:cam0.y-50/rect.height*cam0.h};
    svg.dispatchEvent(new PointerEvent('pointerup',{clientX:x+90,clientY:y+50,pointerId:1,pointerType:'mouse',button:1,bubbles:true}));
    const view=svg.getAttribute('viewBox'),flushed=cameraFrame===0;
    await new Promise(done=>requestAnimationFrame(done));
    svg.setAttribute=set;svg.getBoundingClientRect=get;
    return {beforeFrame,readBurst,pending,afterFrame,unchangedWorld,flushed,stable:view===svg.getAttribute('viewBox'),position:Math.abs(UI.cam.x-expected.x)<1e-7&&Math.abs(UI.cam.y-expected.y)<1e-7,unchanged:snapshot()===before,gesture:UI.gesture,panning:document.body.classList.contains('panning'),visible:getComputedStyle(gOver).visibility};
  },{x,y});
  await page.mouse.up({button:'middle'});
  assert.deepEqual(r,{beforeFrame:0,readBurst:0,pending:true,afterFrame:1,unchangedWorld:true,flushed:true,stable:true,position:true,unchanged:true,gesture:null,panning:false,visible:'visible'});
});

test('camera cancellation and lost capture flush pending movement without leaving panning active',async()=>{
  await fullState();await page.evaluate(()=>hideHome());
  for(const ending of ['pointercancel','lostpointercapture','blur']) {
    const result=await page.evaluate(async ending=>{
      const r=svg.getBoundingClientRect();UI.gesture={type:'pan',sx:r.left+40,sy:r.top+40,cam0:{...UI.cam},rect:r};beginCameraGesture();
      svg.dispatchEvent(new PointerEvent('pointermove',{clientX:r.left+90,clientY:r.top+70,pointerId:1,pointerType:'mouse',buttons:4,bubbles:true}));
      if(ending==='blur')window.dispatchEvent(new Event('blur'));else svg.dispatchEvent(new PointerEvent(ending,{pointerId:1,pointerType:'mouse',bubbles:true}));
      const view=svg.getAttribute('viewBox');await new Promise(done=>requestAnimationFrame(done));
      return {pending:cameraFrame,gesture:UI.gesture,panning:document.body.classList.contains('panning')||FRAME_STREAM.gesture||FRAME_STREAM.active,stable:view===svg.getAttribute('viewBox')};
    },ending);
    assert.deepEqual(result,{pending:0,gesture:null,panning:false,stable:true});
  }
  assert.equal(await page.evaluate(()=>{const r=svg.getBoundingClientRect();zoomAt(r.left+r.width/2,r.top+r.height/2,.95);window.dispatchEvent(new Event('blur'));return !FRAME_STREAM.gesture&&!FRAME_STREAM.active&&!cameraFrame&&!wheelEnd&&!document.body.classList.contains('panning');}),true,'blur also cancels wheel-only streaming');
});

test('touch pinch and left-button camera drag keep their final camera and refresh zoom detail',async()=>{
  await fullState();await page.evaluate(()=>hideHome());
  const r=await page.evaluate(async()=>{
    const b=svg.getBoundingClientRect();
    UI.gesture={type:'press',sx:b.left+10,sy:b.top+10,cam0:{...UI.cam},rect:b,moved:false};
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:b.left+50,clientY:b.top+30,pointerId:1,pointerType:'mouse',buttons:1,bubbles:true}));
    const dragged=!!cameraFrame&&document.body.classList.contains('panning');
    svg.dispatchEvent(new PointerEvent('pointerup',{pointerId:1,pointerType:'mouse',bubbles:true}));
    UI.ptrs.set(11,{x:b.left+50,y:b.top+50});UI.ptrs.set(12,{x:b.left+150,y:b.top+50});
    const cam0={...UI.cam};UI.gesture={type:'pinch',d0:100,cam0,m0:{x:b.left+100,y:b.top+50},rect:b};beginCameraGesture();
    svg.dispatchEvent(new PointerEvent('pointermove',{clientX:b.left+1050,clientY:b.top+50,pointerId:12,pointerType:'touch',bubbles:true}));
    svg.dispatchEvent(new PointerEvent('pointerup',{pointerId:12,pointerType:'touch',bubbles:true}));
    UI.ptrs.clear();
    return {dragged,zoomed:UI.cam.w<cam0.w,detail:UI.detail=== (b.width/UI.cam.w>4.2),pending:cameraFrame,panning:document.body.classList.contains('panning'),gesture:UI.gesture};
  });
  assert.deepEqual(r,{dragged:true,zoomed:true,detail:true,pending:0,panning:false,gesture:null});
});


test('power source follows equivalent relocated wiring and rejects saved wrong-color connections',async()=>{
  await fullState();await remapTB({1:7,7:1,2:17,17:2,3:18,18:3});
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
  const result=await page.evaluate(()=>{
    S.tbCover=false;LIVE.inp.mcb=false;S.cables.powerLeads={};S.cables.power=false;buildTerms();
    connectPowerLead('PWR.R','TB.7.b');connectPowerLead('PWR.T','TB.17.b');connectPowerLead('PWR.E','TB.18.b');
    const correct={...powerLeadMap(S.cables)},good=!powerFault(S.cables,staticLinks(S.wires));
    S.cables.powerLeads={R:correct.T,T:correct.R,E:correct.E};S.cables.power=true;
    const wrong=evalOnce(staticLinks(S.wires),newSim(),{...LIVE.inp,cab:S.cables,fuses:fuseState(),mcb:true,leads:convLeads(),plug:plugMap()});
    return {correct,good,wrongOn:wrong.acOn,smps:wrong.out.smps,error:wrong.powerError};
  });
  assert.deepEqual(result.correct,{R:'TB.7.b',T:'TB.17.b',E:'TB.18.b'});assert.equal(result.good,true);assert.equal(result.wrongOn,false);assert.equal(result.smps,false);assert.match(result.error,/R/);
});

test('partly connected power cable saves, restores and can be reconnected with undo',async()=>{
  await fullState();await page.evaluate(()=>{S.cables={power:false,powerPlaced:{x:35,y:800},powerLeads:{R:'TB.1.b'}};S.tbCover=false;save();});
  await page.reload();await page.waitForFunction(()=>window.SIM);
  assert.deepEqual(await page.evaluate(()=>S.cables),{power:false,powerPlaced:{x:35,y:800},powerLeads:{R:'TB.1.b'}});
  const r=await page.evaluate(()=>{LIVE.inp.mcb=false;connectPowerLead('PWR.T','TB.2.b');connectPowerLead('PWR.E','TB.3.b');const full=powerConnected();selectPowerLead(TERM['PWR.T']);const removed=!S.cables.power&&!powerLeadMap(S.cables).T;undo();return{full,removed,restored:powerConnected(),T:powerLeadMap(S.cables).T};});
  assert.deepEqual(r,{full:true,removed:true,restored:true,T:'TB.2.b'});
});

test('power cable blocks live edits, closed covers and missing earth',async()=>{
  await fullState();const r=await page.evaluate(()=>{
    S.cables={power:false,powerPlaced:{...POWER_POS},powerLeads:{}};buildTerms();S.tbCover=false;LIVE.inp.mcb=true;
    connectPowerLead('PWR.R','TB.1.b');const liveBlocked=!S.cables.powerLeads.R;
    LIVE.inp.mcb=false;S.tbCover=true;connectPowerLead('PWR.R','TB.1.b');const coverBlocked=!S.cables.powerLeads.R;
    S.tbCover=false;connectPowerLead('PWR.R','TB.1.b');connectPowerLead('PWR.T','TB.2.b');
    S.cables.outlet={...OUTLET_POS};S.cables.plugged=true;S.cables.power=true; // Even a malformed save claiming completion cannot omit earth.
    const result=evalOnce(staticLinks(S.wires),newSim(),{...LIVE.inp,mcb:true,cab:S.cables,fuses:fuseState(),leads:convLeads(),plug:plugMap()});
    return {liveBlocked,coverBlocked,ready:powerConnected(),on:result.acOn,error:result.powerError};
  });
  assert.equal(r.liveBlocked,true);assert.equal(r.coverBlocked,true);assert.equal(r.ready,false);assert.equal(r.on,false);assert.match(r.error,/E/);
});

test('legacy relocated power keeps actual terminals and inspection record during migration',async()=>{
  await fullState();await remapTB(Object.fromEntries(Array.from({length:40},(_,i)=>[i+1,40-i])));
  const r=await page.evaluate(()=>{const old=powerTerms(S.cables);S.cables={power:true,powerTerms:old,outlet:{...OUTLET_POS},plugged:true};S.judge={key:judgeKey()};fixState();return {map:powerLeadMap(S.cables),placed:!!powerPlaced(),inspected:judgeRan()};});
  assert.deepEqual(r,{map:{R:'TB.40.b',T:'TB.39.b',E:'TB.38.b'},placed:true,inspected:true});
  assert.deepEqual(await functionalResults(),{checks:[],judge:[],operationPoints:18});
});

test('power and conveyor practice accept desk or floor placement and individual lead connections',async()=>{
  for(const floor of [false,true]){
    const r=await page.evaluate(floor=>{
      const L=LESSONS.find(l=>l.t.includes('전원 케이블')),st=pracSetup(L);
      setMode('prac',st);PRAC.L=L;PRAC.state='run';PRAC.cur=null;PRAC.sig=pracSig();PRAC.good=JSON.stringify(S);renderAll();
      UI.carry={kind:'cable',key:'power',count:1};const h=floor?{x:180-ROOM_X,y:110-ROOM_Y}:L.next().hl.ring;dropCable({x:h.x,y:h.y});
      const afterDrop=PRAC.state;
      S.cables.outlet={...OUTLET_POS};S.cables.plugged=true;for(const [k,,,t] of POWER_LEADS)connectPowerLead('PWR.'+k,t);
      return {afterDrop,state:PRAC.state,complete:L.goal(),leads:powerLeadMap(S.cables)};
    },floor);
    assert.deepEqual(r,{afterDrop:'run',state:'win',complete:true,leads:{R:'TB.1.b',T:'TB.2.b',E:'TB.3.b'}});
    const conveyor=await page.evaluate(floor=>{
      const L=LESSONS.find(l=>l.t==='컨베이어 내려놓기'),st=pracSetup(L);setMode('prac',st);PRAC.L=L;PRAC.state='run';PRAC.cur=null;PRAC.sig=pracSig();PRAC.good=JSON.stringify(S);
      const h=floor?{x:380-ROOM_X,y:280-ROOM_Y}:L.next().hl.ring;UI.carry={kind:'conveyor',key:'conveyor',count:1};dropConveyor({x:h.x,y:h.y});return{state:PRAC.state,complete:L.goal(),fits:!!S.conveyor&&conveyorBounds(S.conveyor).every(r=>rectOnSurface(r,floor?'floor':'desk')),carry:UI.carry};
    },floor);assert.deepEqual(conveyor,{state:'win',complete:true,fits:true,carry:null});
  }
});


test('walkthrough places the cable then connects all three leads and retains a valid inspection',async()=>{
  const result=await page.evaluate(()=>{
    const steps=demoScript(),st=newState(true),power=[];
    for(const step of steps){demoApply(st,step.ops);if(step.text.includes('전원 케이블을 책상')||/^(갈색 R|파란색 T|초록색 E)선/.test(step.text))power.push(JSON.parse(JSON.stringify(st.cables)));}
    setMode('free',st);return {power,ready:!panelExternalConnected(),inspected:judgeRan(),error:transportInspectionValid()?'':powerFault(S.cables,staticLinks(S.wires)),mounted:mountingComplete(),wood:{x:S.wood.x+ROOM_X,y:S.wood.y+ROOM_Y}};
  });
  assert.equal(result.mounted,true);assert.deepEqual(result.wood,{x:380,y:300});assert.equal(result.power.length,4);assert.deepEqual(result.power.map(x=>Object.keys(x.powerLeads).length),[0,1,2,3]);
  assert.deepEqual(result.power.map(x=>x.power),[false,false,false,true]);assert.equal(result.ready,true);assert.equal(result.inspected,true);assert.equal(result.error,'');
});




test('wiring rejection explains endpoints, highlights them and clears after a valid connection',async()=>{
  await fullState();await page.evaluate(()=>{S.cables={power:false,powerPlaced:{...POWER_POS},powerLeads:{}};S.tbCover=false;LIVE.inp.mcb=false;buildTerms();connectPowerLead('PWR.R','TB.2.b');});
  assert.equal(await page.locator('#wiringNotice').isVisible(),true);
  assert.match(await page.locator('#wiringEndpoints').textContent(),/갈색 R/);assert.match(await page.locator('#wiringReason').textContent(),/T 전원 회로.*차단기/);
  assert.equal(await page.locator('#wiringErrorMarks circle').count(),2);
  await page.locator('#wiringFocus').click();
  assert.equal(await page.evaluate(()=>['PWR.R','TB.2.b'].every(id=>{const t=TERM[id],c=UI.cam;return t.x>=c.x&&t.x<=c.x+c.w&&t.y>=c.y&&t.y<=c.y+c.h})),true);
  assert.equal(await page.evaluate(()=>{const r=svg.getBoundingClientRect(),n=$('#wiringNotice').getBoundingClientRect();return ['PWR.R','TB.2.b'].every(id=>{const t=TERM[id],x=r.left+(t.x-UI.cam.x)/UI.cam.w*r.width,y=r.top+(t.y-UI.cam.y)/UI.cam.h*r.height;return x<n.left||x>n.right||y<n.top||y>n.bottom;});}),true,'notice must not cover the highlighted endpoints');
  await page.evaluate(()=>connectPowerLead('PWR.R','TB.1.b'));
  assert.equal(await page.locator('#wiringNotice').isHidden(),true);assert.equal(await page.locator('#wiringErrorMarks').count(),0);
});

test('AC DC and conveyor wiring errors show persistent guidance without adding a wire',async()=>{
  await fullState();await page.evaluate(()=>{S.tbCover=false;for(const f of Object.values(S.fr))f.covered=false;addWire('MCB.B1','SMPS.V2');});
  assert.match(await page.locator('#wiringReason').textContent(),/220V.*24V/);
  assert.equal(await page.evaluate(()=>S.wires.some(w=>w.a==='MCB.B1'&&w.b==='SMPS.V2')),false);
  await page.evaluate(()=>connectLead('CV.S1','R1.13'));
  assert.match(await page.locator('#wiringReason').textContent(),/단자대.*아래쪽/);
  await page.evaluate(()=>{const w=S.wires.find(w=>w.a==='TB.1.t'&&w.b==='MCB.B1');UI.replug={w,end:'a',keep:'MCB.B1'};finishReplug(TERM['SMPS.V2']);});
  assert.match(await page.locator('#wiringReason').textContent(),/220V.*24V/);
  await page.setViewportSize({width:390,height:844});
  const box=await page.locator('#wiringNotice').boundingBox();assert.ok(box.width<=390);
  await page.locator('#wiringClose').click();assert.equal(await page.locator('#wiringNotice').isHidden(),true);
});




test('home adds practical fault drills without the retired 3D workshop or quizzes',async()=>{
  assert.equal(await page.locator('.hm-card').count(),6);
  assert.equal(await page.locator('[data-home="lab3d"]').count(),0);
  assert.equal(await page.locator('[data-home="quiz"]').count(),0);
  assert.equal(await page.evaluate(()=>typeof QUIZ_BANK),'undefined');
  for(const route of ['help','strip','prac','fault']){
    await page.locator(`[data-home="${route}"]`).click();
    assert.equal(await page.locator('.hm-top h1').count(),1);
    await page.locator('.hm-back[data-home="main"]').click();
  }
});


test('old workshop bookmarks return to 2D without loading 3D assets or changing saved work', async () => {
  await fullState();
  const saved = await page.evaluate(() => {
    // Pause the work clock before comparing saved bytes: leaving active work
    // legitimately saves any extra elapsed second in beforeunload.
    showHome();
    save();
    const ex = pClone(S); ex.exam = { on: true }; ex.elapsed = 123000; ex.op.labels.L_hmi = '시험';
    localStorage.setItem(STORE_EXAM, JSON.stringify(ex));
    localStorage.setItem(STORE_PRAC, JSON.stringify({ done: { '1-1': 12500 } }));
    return [STORE, STORE_EXAM, STORE_PRAC].map(key => localStorage.getItem(key));
  });
  const threeRequests = [];
  page.on('request', req => { if (/\/(?:lab-3d|vendor)\//.test(req.url())) threeRequests.push(req.url()); });
  for (const suffix of ['', '?mode=circuit']) {
    await page.goto(origin + '/lab-3d.html' + suffix);
    await page.waitForURL(origin + '/index.html');
    await page.waitForFunction(() => window.SIM);
    await page.evaluate(() => clearInterval(LIVE.timer));
    assert.equal(await page.locator('#home').isVisible(), true);
    assert.equal(await page.locator('.hm-card').count(), 6);
    assert.deepEqual(await page.evaluate(() => [STORE, STORE_EXAM, STORE_PRAC].map(key => localStorage.getItem(key))), saved);
  }
  assert.deepEqual(threeRequests, []);
  await page.locator('[data-home="free"]').click();
  assert.equal(await page.evaluate(() => scoreSheet().total), 30);
});

test('all 10 fault cases and 19 challenge pairs are observable, repairable, and require both repairs', async () => {
  const results = await page.evaluate(() => {
    const keep = S, cases = [...fdPool(1), ...fdPool(2)], rows = [];
    try {
      for (const ids of cases) {
        const st = fdBuild(ids);
        if (!st) { rows.push({ ids, valid: false }); continue; }
        S = pClone(st); buildTerms();
        const initial = fdReport(), broken = initial.bad.length;
        const failing = JUDGE.filter(c => !initial.judge.res[c.id].ok).map(c => c.id);
        const partial = ids.length === 2 ? ids.map(id => {
          S = pClone(st); FD_SOURCE[id].fix(); buildTerms();
          const report = fdReport();
          return {bad:report.bad.length, failing:JUDGE.filter(c=>!report.judge.res[c.id].ok).map(c=>c.id)};
        }) : [];
        S = pClone(st); for (const id of ids) FD_SOURCE[id].fix(); buildTerms();
        rows.push({ ids, valid: true, broken, failing, partial, repaired: fdReport().bad.length });
      }
    } finally { S = keep; buildTerms(); }
    return rows;
  });
  assert.equal(results.length, 29);
  for (const r of results) {
    assert.equal(r.valid, true, `generated ${r.ids}`);
    assert.ok(r.broken > 0, `fault must affect real operation: ${r.ids}`);
    assert.ok(r.partial.every(p => p.bad > 0), `both faults must be fixed: ${r.ids}`);
    if (r.partial.length) for (const [i,p] of r.partial.entries()) {
      assert.ok(p.failing.some(k => !r.partial[1-i].failing.includes(k)), `each fault must have a distinct observable failure: ${r.ids}`);
      assert.ok(p.failing.every(k => r.failing.includes(k)), `both-fault symptoms must include each fault's failures: ${r.ids}`);
    }
    assert.equal(r.repaired, 0, `full repair must work: ${r.ids}`);
  }
});

test('random fault bags cover every case before repeating and avoid a repeated boundary case', async () => {
  const results = await page.evaluate(() => [1,2].map(level => {
    const n = fdPool(level).length, draws = Array.from({length: n}, () => fdKey(fdDraw(level))), next = fdKey(fdDraw(level));
    return { n, draws, next, bagSaved: !!localStorage.getItem(STORE_FAULT + '.deck') };
  }));
  for (const r of results) {
    assert.equal(new Set(r.draws).size, r.n);
    assert.notEqual(r.next, r.draws.at(-1));
    assert.equal(r.bagSaved, true);
  }
});

test('fault hints remain reachable from the board with a collapsed sidebar and on narrow screens',async()=>{
  for(const width of [1280,390]){
    await page.setViewportSize({width,height:850});
    await page.evaluate(()=>{fdEnter(fdBuild([1],'intro'));document.querySelector('.main').classList.add('side-off');});
    const open=page.locator('#pracCap [data-fd="show-hints"]');await open.click();
    assert.equal(await page.locator('#faultHints').isVisible(),true);
    assert.deepEqual(await page.evaluate(()=>S.fault.hints),[0]);
    for(let n=1;n<=3;n++){await page.locator('#faultHints [data-fd="hint"]').click();assert.deepEqual(await page.evaluate(()=>S.fault.hints),[n]);}
    assert.equal(await page.locator('#faultHints [data-fd="hint"]').isDisabled(),true);
    await page.locator('#faultHints [data-fd="locate"]').click();
    assert.equal(await page.locator('#modal').isHidden(),true);assert.ok(await page.locator('#faultHintMarks circle').count()>0);
    await page.evaluate(()=>{pracStart(LESSONS.find(l=>l.fault).id);closeModal();});
    const hint=page.locator('#pracCap [data-pr="hint"]');await hint.click();
    assert.equal(await page.evaluate(()=>PRAC.hint),1);assert.equal(await page.evaluate(()=>PRAC.assist),true);
    await hint.click();assert.equal(await hint.isDisabled(),true);
  }
  await page.evaluate(()=>fdRankStart(true));
  assert.equal(await page.locator('#pracCap [data-fd="show-hints"]').count(),0);
  await page.evaluate(()=>showFaultHints());assert.equal(await page.locator('#modal').isHidden(),true);
});

test('fault practice shows symptoms first, reveals hints in stages, and resumes without changing other modes', async () => {
  await fullState();
  await page.evaluate(() => {
    save(); const ex = pClone(S); ex.exam = {on:true}; ex.elapsed = 123000;
    localStorage.setItem(STORE_EXAM, JSON.stringify(ex));
    localStorage.setItem(STORE_PRAC, JSON.stringify({done:{'1-1':12000}}));
    localStorage.setItem(STORE_FAULT + '.deck', JSON.stringify({'1':['1']}));
    setMode('exam', ex);
  });
  await page.locator('#btnHome').click();
  const saved = await page.evaluate(() => [STORE,STORE_EXAM,STORE_PRAC].map(k => localStorage.getItem(k)));
  await page.locator('[data-home="fault"]').click();
  await page.locator('[data-fd="start"][data-level="1"]').click();
  assert.equal(await page.evaluate(() => MODE), 'fault');
  assert.equal(await page.locator('#home').isHidden(), true);
  assert.equal(await page.locator('#btnDemo').isHidden(), true);
  assert.equal(await page.locator('#btnGuide').isHidden(), true);
  assert.equal(await page.locator('#faultHintMarks').count(), 0);
  assert.ok(await page.locator('#steps .todo').count() > 0);
  assert.equal(await page.evaluate(() => document.querySelector('#nextWrap').textContent.includes(FD_SOURCE[1].reveal)), false);
  const hint = page.locator('#nextWrap [data-fd="hint"]');
  await hint.click(); assert.deepEqual(await page.evaluate(() => S.fault.hints), [1]);
  assert.equal(await page.locator('[data-fd="locate"]').count(), 0);
  await hint.click();
  assert.equal(await page.locator('[data-fd="locate"]').count(), 0);
  await hint.click(); await page.locator('[data-fd="locate"]').click();
  assert.equal(await page.locator('#faultHintMarks circle').count(), 2);
  assert.equal(await page.evaluate(() => document.querySelector('#nextWrap').textContent.includes(FD_SOURCE[1].reveal)), false);
  assert.equal(await hint.isDisabled(), true);
  await page.locator('#pracCap [data-fd="judge"]').click();
  assert.match(await page.locator('#modalCard h2').textContent(), /아직/);
  await page.locator('#modal [data-act="close"]').click();
  assert.equal(await page.evaluate(() => S.fault.status), 'run');
  await page.locator('#btnHome').click();
  await page.reload(); await page.waitForFunction(() => window.SIM);
  await page.evaluate(() => clearInterval(LIVE.timer));
  await page.locator('[data-home="fault"]').click();
  await page.locator('[data-fd="resume"]').click();
  assert.deepEqual(await page.evaluate(() => ({ids:S.fault.ids,hints:S.fault.hints,attempts:S.fault.attempts,status:S.fault.status})),{ids:[1],hints:[3],attempts:1,status:'run'});
  assert.deepEqual(await page.evaluate(() => [STORE,STORE_EXAM,STORE_PRAC].map(k => localStorage.getItem(k))), saved);
});

async function faultClickTerminal(id) {
  const point = await page.evaluate(id => {
    const t = TERM[id], r = svg.getBoundingClientRect(), c = UI.cam;
    return {x:r.left + (t.x-c.x)/c.w*r.width, y:r.top + (t.y-c.y)/c.h*r.height};
  }, id);
  await page.mouse.click(point.x, point.y);
}

test('physical terminal clicks repair a fault and complete practice through real operation checks', async () => {
  await page.evaluate(() => localStorage.setItem(STORE_FAULT+'.deck', JSON.stringify({'1':['5']})));
  await page.locator('[data-home="fault"]').click();
  await page.locator('[data-fd="start"][data-level="1"]').click();
  await page.evaluate(() => { setTool('meter'); fitAvoid(span2('R4.14','TB.14.t')); });
  await faultClickTerminal('R4.14'); await faultClickTerminal('TB.14.t');
  assert.equal(await page.evaluate(() => UI.meter.b), 'TB.14.t');
  assert.match(await page.evaluate(() => meterRead(UI.meter.a, UI.meter.b).txt), /∞/);
  await page.locator('[data-tool="wire"]').click();
  await faultClickTerminal('R4.14'); await faultClickTerminal('TB.14.t');
  assert.equal(await page.evaluate(() => S.wires.some(w => pairKey(w.a,w.b)===pairKey('R4.14','TB.14.t'))), true);
  await page.locator('#pracCap [data-fd="judge"]').click();
  assert.equal(await page.evaluate(() => S.fault.status), 'win');
  assert.match(await page.locator('#modalCard h2').textContent(), /고장을 해결/);
  await page.locator('#modal [data-fd="next"]').click();
  assert.equal(await page.evaluate(() => S.fault.status), 'run');
  assert.notDeepEqual(await page.evaluate(() => S.fault.ids), [5]);
});

test('fault inspection accepts equivalent terminal relocation and undo cannot reset hint or check counts', async () => {
  await page.evaluate(() => fdEnter(fdBuild([1])));
  await page.evaluate(() => { snap(); FD_SOURCE[1].fix(); commit(); fdHint(0); });
  await remapTB({'18':19,'19':18});
  await page.locator('#pracCap [data-fd="judge"]').click();
  assert.equal(await page.evaluate(() => S.fault.status), 'win');
  assert.equal(await page.evaluate(() => S.convLeads['S+']), 'TB.18.b');
  await page.evaluate(() => { closeModal(); undo(); });
  assert.deepEqual(await page.evaluate(() => ({hints:S.fault.hints,attempts:S.fault.attempts,status:S.fault.status})), {hints:[1],attempts:1,status:'run'});
});

test('fault practice menu and staged hints fit narrow dark screens; retry preserves the selected faults', async () => {
  await page.setViewportSize({width:390,height:844}); await page.emulateMedia({colorScheme:'dark'});
  await page.locator('[data-home="fault"]').click();
  assert.ok(await page.evaluate(() => document.querySelector('#home').scrollWidth <= innerWidth));
  await page.locator('[data-fd="start"][data-level="2"]').click();
  const ids = await page.evaluate(() => S.fault.ids);
  await page.evaluate(() => fdJudge());
  assert.ok(await page.locator('#modalCard .pr-jr li span').first().evaluate(el => el.getBoundingClientRect().width > 100));
  await page.locator('#modal [data-act="close"]').click();
  await page.evaluate(() => { fdHint(0);fdHint(0);fdHint(0); });
  assert.ok(await page.locator('#nextWrap').evaluate(el => el.scrollWidth<=el.clientWidth));
  await page.locator('#btnReset').click();
  await page.locator('#modal [data-act="ok"]').click();
  assert.deepEqual(await page.evaluate(() => S.fault.ids),ids);
  assert.deepEqual(await page.evaluate(() => S.fault.hints),[0,0]);
  assert.equal(await page.evaluate(() => S.fault.attempts),0);
});

test('live switching retains unchanged device and wire SVG nodes without recalculating physical routes', async () => {
  await fullState();
  const result=await page.evaluate(()=>{
    S.opBack=false;buildTerms();renderAll();LIVE.inp.mcb=true;liveStep(0);
    const panel=gWorld.querySelector('[data-scene-part="panel"] path'),wire=gWorld.querySelector('[data-scene-part^="wire-inner-2:"] path');
    const r3=S.inst.find(i=>names()[i.id]==='R3'),relay=gWorld.querySelector(`[data-scene-part="device-${r3.id}"]`),off=relay.innerHTML;
    const original=calculateBasePts;let calculations=0;calculateBasePts=(...args)=>{calculations++;return original(...args);};
    liveDown('pb1');liveRelease();const on=!!LIVE.out.plc,relayChanged=off!==relay.innerHTML;
    liveDown('pb1');liveRelease();const turnedOff=!LIVE.out.plc;
    calculateBasePts=original;
    const retained=panel===gWorld.querySelector('[data-scene-part="panel"] path')&&wire===gWorld.querySelector('[data-scene-part^="wire-inner-2:"] path');
    const roles=[...gWorld.children].map(n=>/^wire-inner-(\d):/.exec(n.dataset.scenePart)).filter(Boolean).map(m=>+m[1]);
    return{calculations,on,turnedOff,relayChanged,retained,paintOrder:roles.every((n,i)=>!i||n>=roles[i-1])};
  });
  assert.deepEqual(result,{calculations:0,on:true,turnedOff:true,relayChanged:true,retained:true,paintOrder:true});
});

test('tie input bursts calculate once per frame, retain unrelated SVG, and save the final release position with undo', async () => {
  await fullState();
  const result=await page.evaluate(async()=>{
    S.finished=true;S.opBack=true;buildTerms();renderAll();fitOp();
    const t=S.ties[0];tieToNew(t);snap();
    const geo=tieGeo(t),r=svg.getBoundingClientRect(),sx=r.left+(geo.M.x-UI.cam.x)/UI.cam.w*r.width,sy=r.top+(geo.M.y-UI.cam.y)/UI.cam.h*r.height;
    const g={type:'tiemove',t,sx,sy,p0:{...geo.M},c0:{...t.c},rank:geo.rank,moved:true,rect:r};UI.gesture=g;
    const before={...t.c},panel=gWorld.querySelector('[data-scene-part="panel"] path'),wireSig0=wireSig();
    const original=tieDrag;let calls=0;tieDrag=(...args)=>{calls++;return original(...args);};
    for(let i=1;i<=120;i++)svg.dispatchEvent(new PointerEvent('pointermove',{clientX:sx+i*.04,clientY:sy,pointerId:1,pointerType:'mouse',buttons:1,bubbles:true}));
    const beforeFrame=calls;await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)));const afterFrame=calls;
    const end=toWorkWorld(sx+5.4,sy),expected={x:Math.round((g.c0.x+end.x-g.p0.x)*100)/100,y:Math.round((g.c0.y+end.y-g.p0.y)*100)/100};
    svg.dispatchEvent(new PointerEvent('pointerup',{clientX:sx+5.4,clientY:sy,pointerId:1,pointerType:'mouse',button:0,bubbles:true}));
    tieDrag=original;const saved=loadKey(STORE).ties[0].c;
    const retained=panel===gWorld.querySelector('[data-scene-part="panel"] path'),connected=wireSig0===wireSig(),atEnd={...S.ties[0].c};
    const finalMarkup=[...gWorld.children].map(n=>n._markup).join('');await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)));const stable=finalMarkup===[...gWorld.children].map(n=>n._markup).join('');
    undo();return{beforeFrame,afterFrame,expected,atEnd,saved,retained,connected,stable,undone:JSON.stringify(before)===JSON.stringify(S.ties[0].c)};
  });
  assert.equal(result.beforeFrame,0);assert.equal(result.afterFrame,1);
  assert.deepEqual(result.atEnd,result.expected);assert.deepEqual(result.saved,result.expected);
  for(const key of ['retained','connected','stable','undone'])assert.equal(result[key],true,key);
});

test('tie release, cancellation, lost capture and focus loss flush pending motion without a later stale frame', async () => {
  for(const end of ['pointerup','pointercancel','lostpointercapture','blur']){
    await fullState();
    const result=await page.evaluate(async end=>{
      S.finished=true;fitOp();const t=S.ties[0];tieToNew(t);snap();
      const geo=tieGeo(t),r=svg.getBoundingClientRect(),sx=r.left+(geo.M.x-UI.cam.x)/UI.cam.w*r.width,sy=r.top+(geo.M.y-UI.cam.y)/UI.cam.h*r.height;
      const g={type:'tiemove',t,sx,sy,p0:{...geo.M},c0:{...t.c},rank:geo.rank,moved:true,rect:r};UI.gesture=g;
      const cx=sx+5,point=toWorkWorld(cx,sy),expected={x:Math.round((g.c0.x+point.x-g.p0.x)*100)/100,y:Math.round((g.c0.y+point.y-g.p0.y)*100)/100};
      svg.dispatchEvent(new PointerEvent('pointermove',{clientX:cx,clientY:sy,pointerId:1,pointerType:'mouse',buttons:1,bubbles:true}));
      if(end==='blur')window.dispatchEvent(new Event('blur'));
      else svg.dispatchEvent(new PointerEvent(end,{clientX:cx,clientY:sy,pointerId:1,pointerType:'mouse',bubbles:true}));
      const after={...S.ties[0].c},html=[...gWorld.children].map(n=>n._markup).join('');
      await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)));
      return{expected,after,gesture:UI.gesture,pending:g.raf,stable:html===[...gWorld.children].map(n=>n._markup).join(''),saved:loadKey(STORE).ties[0].c};
    },end);
    assert.deepEqual(result.after,result.expected,end);assert.deepEqual(result.saved,result.expected,end);
    assert.equal(result.gesture,null,end);assert.equal(result.pending,0,end);assert.equal(result.stable,true,end);
  }
});

test('fault catalog hides all names until an actual repair passes and keeps reveals after reload', async () => {
  await page.locator('[data-home="fault"]').click();
  assert.equal(await page.locator('.fault-case').count(),10);
  assert.deepEqual(await page.locator('.fault-case b').allTextContents(),Array.from({length:10},(_,i)=>`고장 ${i+1}`));
  await page.locator('[data-fd="select"][data-id="0"]').click();
  for(let i=0;i<4;i++) await page.locator('#nextWrap [data-fd="hint"]').click();
  assert.equal(await page.evaluate(()=>fdProgress()[0]),undefined);
  assert.equal(await page.evaluate(()=>document.querySelector('#nextWrap').textContent.includes(FD_SOURCE[0].reveal)),true);
  await page.locator('#pracCap [data-fd="judge"]').click();
  assert.equal(await page.evaluate(()=>fdProgress()[0]),undefined);
  await page.evaluate(()=>{closeModal();FD_SOURCE[0].fix();buildTerms();fdJudge();});
  await page.locator('#modal [data-fd="menu"]').click();
  assert.equal(await page.locator('.fault-case[data-id="0"] b').textContent(),'퓨즈 고장');
  assert.equal(await page.locator('.fault-case.done').count(),1);
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.evaluate(()=>clearInterval(LIVE.timer));
  await page.locator('[data-home="fault"]').click();
  assert.equal(await page.locator('.fault-case[data-id="0"] b').textContent(),'퓨즈 고장');
  assert.equal(await page.locator('.fault-case[data-id="1"] b').textContent(),'고장 2');
});

test('four hint levels obey study, introductory and challenge limits, including direct action guards', async () => {
  const result=await page.evaluate(()=>['study','intro','challenge'].map(kind=>{
    const ids=kind==='challenge'?[1,2]:[1];fdEnter(fdBuild(ids,kind));
    for(let i=0;i<6;i++) fdHint(0);
    fdLocate(0);
    return {kind,hints:S.fault.hints[0],answer:$('#nextWrap').textContent.includes(FD_SOURCE[1].reveal),marks:!!$('#faultHintMarks'),disabled:$('#nextWrap [data-fd="hint"]').disabled};
  }));
  assert.deepEqual(result,[{kind:'study',hints:4,answer:true,marks:true,disabled:true},{kind:'intro',hints:3,answer:false,marks:true,disabled:true},{kind:'challenge',hints:2,answer:false,marks:false,disabled:true}]);
});

test('ranked faults require all ten repairs, cannot skip or request hints, and resume one timed run', async () => {
  await page.locator('[data-home="ranks"]').click();
  await page.locator('#rankName').fill('만기');await page.locator('[data-rank="name"]').click();
  await page.locator('[data-rank="tab"][data-type="fault"]').click();
  await page.locator('[data-fd="rank"]').click();await page.locator('#modal [data-act="ok"]').click();
  const initial=await page.evaluate(()=>{S.fault.rank.startedAt-=60000;save();return pClone(S.fault.rank);});
  assert.equal(new Set(initial.order).size,10);
  await page.evaluate(()=>{fdHint(0);fdLocate(0);fdNext();});
  assert.equal(await page.locator('[data-fd="hint"]').count(),0);
  assert.equal(await page.locator('#faultHintMarks').count(),0);
  assert.equal(await page.evaluate(()=>S.fault.rank.index),0);
  assert.deepEqual(await page.evaluate(()=>S.fault.hints),[0]);
  await page.evaluate(()=>fdJudge());
  assert.equal(await page.locator('#modalCard .pr-jr small').count(),0,'rank inspection must not reveal repair clues');
  await page.evaluate(()=>{closeModal();FD_SOURCE[S.fault.ids[0]].fix();buildTerms();fdJudge();fdNext();});
  assert.equal(await page.evaluate(()=>rankRead().length),0,'partial clear is not ranked');
  await page.locator('#btnHome').click();await page.reload();await page.waitForFunction(()=>window.SIM);
  await page.evaluate(()=>clearInterval(LIVE.timer));
  await page.locator('[data-home="fault"]').click();await page.locator('[data-fd="resume"]').click();
  const resumed=await page.evaluate(()=>pClone(S.fault.rank));
  assert.equal(resumed.id,initial.id);assert.equal(resumed.startedAt,initial.startedAt);assert.deepEqual(resumed.order,initial.order);assert.equal(resumed.index,1);
  const complete=await page.evaluate(()=>{
    localStorage.setItem(RANK_PROFILE,'후배');
    for(let i=1;i<10;i++){
      closeModal();FD_SOURCE[S.fault.ids[0]].fix();buildTerms();fdJudge();
      if(i<9)fdNext();
    }
    const row=rankRead()[0],count=rankRead().length;
    fdJudge();return {row,count,countAgain:rankRead().length,progress:Object.keys(fdProgress()).length};
  });
  assert.equal(complete.count,1);assert.equal(complete.countAgain,1);assert.equal(complete.row.name,'만기');assert.equal(complete.row.type,'fault');assert.ok(complete.row.t>=60000);assert.equal(complete.progress,10);
  await page.locator('#modal [data-fd="next"]').click();
  assert.equal(await page.locator('[data-rank="tab"][data-type="fault"]').getAttribute('aria-pressed'),'true');
  assert.match(await page.locator('.rank-table').textContent(),/만기/);
});

test('exam ranking snapshots submitted score and starting nickname and excludes example-filled work', async () => {
  await page.evaluate(()=>localStorage.setItem(RANK_PROFILE,'시험생'));
  await page.locator('[data-home="exam"]').click();await page.locator('#modal [data-act="ok"]').click();
  const record=await page.evaluate(()=>{
    const ex=S.exam;S=pClone(pracRef());S.exam=ex;S.usedFill=false;S.elapsed=65000;S.selfChk={'1-4':true};buildTerms();
    localStorage.setItem(RANK_PROFILE,'바뀐이름');submitExam(false);
    const row=rankRead()[0];S.selfChk={};submitExam(false);return {row,count:rankRead().length,score:row.score};
  });
  assert.equal(record.row.name,'시험생');assert.equal(record.row.type,'exam');assert.equal(record.row.t,65000);assert.equal(record.count,1);assert.equal(record.score,30);
  await page.evaluate(()=>{closeModal();S.exam={on:true,rankId:runId(),rankName:'예시사용'};S.usedFill=true;submitExam(false);});
  assert.equal(await page.evaluate(()=>rankRead().length),1);
});

test('strip ranking records only saved inspected sets with the starting nickname and ranks quality first', async () => {
  await page.evaluate(()=>localStorage.setItem(RANK_PROFILE,'선따기'));
  await page.locator('[data-home="strip"]').click();await page.locator('[data-home="s-start"]').click();
  await page.evaluate(()=>{const d=stripData();d.cur-=25000;stripSave(d);localStorage.setItem(RANK_PROFILE,'다른이름');});
  await page.locator('[data-home="s-stop"]').click();
  await page.reload();await page.waitForFunction(()=>window.SIM);await page.evaluate(()=>clearInterval(LIVE.timer));
  await page.locator('[data-home="strip"]').click();
  assert.equal(await page.evaluate(()=>rankRead().length),0);
  await page.locator('[data-home="s-ck"][data-k="cut"][data-d="1"]').click();
  await page.locator('[data-home="s-save"]').click();
  const rows=await page.evaluate(()=>{
    rankRecord({id:'clean',type:'strip',name:'천천히정확히',t:90000,bad:0});
    rankRecord({id:'faster',type:'strip',name:'선따기',t:10000,bad:2});
    rankRecord({id:'repeat',type:'strip',name:'더빠름',t:20000,bad:1});
    rankRecord({id:'repeat',type:'strip',name:'중복',t:1,bad:0});
    return {raw:rankRead(),best:rankBest('strip')};
  });
  assert.equal(rows.raw[0].name,'선따기');assert.equal(rows.raw[0].bad,1);assert.ok(rows.raw[0].t>=25000);
  assert.deepEqual(rows.best.map(r=>r.name),['천천히정확히','더빠름','선따기']);assert.equal(rows.raw.length,4);
});

test('local rank UI escapes nicknames, uses shared positions for ties, fits mobile and reports storage failures', async () => {
  await page.setViewportSize({width:390,height:844});
  await page.evaluate(()=>{
    rankRecord({id:'a',type:'exam',name:'<img src=x>',score:29,t:10000});
    rankRecord({id:'b',type:'exam',name:'공동',score:29,t:10000});
    rankRecord({id:'c',type:'exam',name:'삼등',score:28,t:1000});
    showHome('ranks');
  });
  assert.equal(await page.locator('.rank-table img').count(),0);
  assert.deepEqual(await page.locator('.rank-table tbody tr td:first-child').allTextContents(),['1','1','3']);
  assert.ok(await page.evaluate(()=>$('#home').scrollWidth<=innerWidth));
  assert.equal(await page.evaluate(()=>{
    const original=Storage.prototype.setItem;
    Storage.prototype.setItem=()=>{throw new Error('full');};
    try{return rankRecord({id:'fail',type:'fault',name:'실패',t:1000});}finally{Storage.prototype.setItem=original;}
  }),false);
  assert.match(await page.locator('#toast').textContent(),/저장하지 못/);
  await page.evaluate(()=>{localStorage.setItem(RANK_KEY,'{bad');localStorage.setItem(STORE_FAULT+'.cleared','[]');renderHome();});
  assert.equal(await page.locator('.rank-table').count(),0);
  await page.locator('#rankName').fill('');await page.locator('[data-rank="name"]').click();
  assert.match(await page.locator('#rankFeedback').textContent(),/닉네임/);
  await page.locator('#rankName').fill('저장오류');
  await page.evaluate(()=>{window.originalRankSet=Storage.prototype.setItem;Storage.prototype.setItem=()=>{throw new Error('full');};});
  await page.locator('[data-rank="name"]').click();
  assert.match(await page.locator('#rankFeedback').textContent(),/저장하지 못/);
  await page.evaluate(()=>Storage.prototype.setItem=window.originalRankSet);
});

test('online rank consent, anonymous upload, shared positions and nickname escaping work in the browser',async()=>{
 const calls=[];let submitted=false;
 await page.route('https://yljvxdqocewwaqvlfuds.supabase.co/**',async route=>{
  const request=route.request(),url=request.url();calls.push({url,body:request.postDataJSON()});
  const row={name:'<img src=x>',tag:'1234abcd',t:25000,score:29,bad:null,at:'2026-11-10T01:00:00Z',place:2};
  let data=[];
  if(url.includes('signup'))data={access_token:'test-access',refresh_token:'test-refresh',expires_at:9999999999};
  else if(url.includes('submit_record')){submitted=true;data=true;}
  else data=[row];
  await route.fulfill({contentType:'application/json',headers:{'Access-Control-Allow-Origin':'*'},body:JSON.stringify(data)});
 });
 await page.evaluate(()=>rankRecord({id:'browser-one',type:'exam',name:'학생',t:60000,score:29}));
 await page.locator('[data-home="ranks"]').click();assert.equal(calls.length,0);
 await page.locator('[data-rank="scope"][data-scope="online"]').click();assert.equal(calls.length,0);
 await page.locator('[data-rank="online-toggle"]').click();
 await page.waitForFunction(()=>ONLINE.snapshot().lists.exam);
 assert.equal(await page.locator('.rank-table img').count(),0);assert.equal(await page.locator('.rank-table tbody tr td').first().textContent(),'2');
 assert.equal(calls.some(c=>c.url.includes('signup')),false);
 await page.locator('#rankName').fill('입력중인닉네임');
 await page.locator('[data-rank="refresh"]').click();await page.waitForFunction(()=>!ONLINE.snapshot().loading.exam);
 assert.equal(await page.locator('#rankName').inputValue(),'입력중인닉네임');
 await page.locator('[data-rank="upload"]').click();await page.waitForFunction(()=>ONLINE.snapshot().pending===0&&!ONLINE.snapshot().sending);
 assert.equal(submitted,true);assert.equal(calls.find(c=>c.url.includes('submit_record')).body.p_name,'학생');
 await page.locator('[data-rank="scope"][data-scope="local"]').click();assert.match(await page.locator('.rank-table').textContent(),/학생/);
});

test('online failures retain local and queued records across reload and missing SQL has a clear message',async()=>{
 let offline=true;
 await page.route('https://yljvxdqocewwaqvlfuds.supabase.co/**',async route=>{
  if(offline)return route.abort();
  const url=route.request().url();let data=url.includes('signup')?{access_token:'test-access',refresh_token:'test-refresh',expires_at:9999999999}:url.includes('submit_record')?true:[];
  await route.fulfill({contentType:'application/json',headers:{'Access-Control-Allow-Origin':'*'},body:JSON.stringify(data)});
 });
 await page.evaluate(()=>{ONLINE.enable(true);rankRecord({id:'offline-row',type:'fault',name:'대기학생',t:30000});return ONLINE.sync();});
 assert.equal(await page.evaluate(()=>ONLINE.snapshot().pending),1);
 await page.reload();await page.waitForFunction(()=>window.SIM);await page.evaluate(()=>clearInterval(LIVE.timer));
 assert.equal(await page.evaluate(()=>ONLINE.snapshot().pending),1);assert.equal(await page.evaluate(()=>rankRead()[0].name),'대기학생');
 offline=false;
 await page.locator('[data-home="ranks"]').click();await page.locator('[data-rank="scope"][data-scope="online"]').click();
 await page.locator('[data-rank="refresh"]').click();await page.waitForFunction(()=>ONLINE.snapshot().pending===0&&!ONLINE.snapshot().sending);
 await page.unroute('https://yljvxdqocewwaqvlfuds.supabase.co/**');
 await page.route('https://yljvxdqocewwaqvlfuds.supabase.co/**',route=>route.fulfill({status:404,contentType:'application/json',headers:{'Access-Control-Allow-Origin':'*'},body:JSON.stringify({code:'PGRST202'})}));
 await page.locator('[data-rank="refresh"]').click();await page.waitForFunction(()=>!ONLINE.snapshot().loading.exam);
 assert.match(await page.locator('#onlineStatus').textContent(),/SQL/);
});

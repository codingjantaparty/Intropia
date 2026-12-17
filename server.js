import {createServer} from 'node:http'
import {readFile} from 'node:fs/promises'
import {WebSocketServer} from 'ws'
import {spawn,toggle,tick,reset} from './public/sim.js'
const paths=new Map(['index.html','main.js','city.js','sim.js','style.css'].map(s=>['/'+s,'public/'+s]))
for(const name of ['three.module.js','three.core.js'])paths.set('/'+name,'node_modules/three/build/'+name)
paths.set('/', 'public/index.html')
const server=createServer(async(req,res)=>{
 const path=paths.get(req.url.split('?')[0])
 if(!path)return res.writeHead(404).end()
 try{
  const data=await readFile(new URL(path,import.meta.url))
  res.setHeader('Content-Type',path.endsWith('.js')?'text/javascript':path.endsWith('.css')?'text/css':'text/html')
  res.end(data)
 }catch{res.writeHead(500).end()}
})
const sockets=new WebSocketServer({server,maxPayload:512})
const players=new Map()
sockets.on('connection',(ws,req)=>{
 if(req.headers.origin!=='http://'+req.headers.host)return ws.close(1008)
 let id=0
 while(players.has(id))id++
 if(id>=8)return ws.close(1013,'Full')
 const p=spawn(id)
 players.set(id,p)
 ws.send(JSON.stringify({id}))
 ws.keys=[]
 ws.on('message',raw=>{
  try{
   const action=JSON.parse(raw)
   if(Array.isArray(action))ws.keys=action
   if(action==='e')toggle(p)
   if(action==='r')reset(p)
  }catch{}
 })
 ws.player=p
 ws.on('error',()=>ws.terminate())
 ws.on('close',()=>players.delete(id))
})
let frame=0
setInterval(()=>{
 for(const ws of sockets.clients)if(ws.player)tick(ws.player,ws.keys,1/60)
 if(++frame%3)return
 const packet=JSON.stringify({players:[...players.values()],time:Date.now()})
 for(const ws of sockets.clients)if(ws.readyState===1&&ws.bufferedAmount<8192)ws.send(packet)
},1000/60)
server.listen(Number(process.env.PORT||3077),process.env.HOST||'127.0.0.1',()=>console.log('MCV India listening',server.address()))


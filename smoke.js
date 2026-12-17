import {chromium} from 'playwright'
const browser=await chromium.launch({executablePath:process.env.CHROME_PATH,args:['--enable-unsafe-swiftshader']})
try{
const page=async()=>{
 const p=await browser.newPage({viewport:{width:1100,height:680}})
 p.on('pageerror',console.error);p.on('console',m=>console.log(m.text().slice(0,250)))
 await p.goto('http://127.0.0.1:3077',{waitUntil:'domcontentloaded',timeout:60000})
 await p.waitForSelector('#place:not(:empty)',{timeout:10000})
 return p
}
const p=await page()
await p.screenshot({path:'preview.jpg'})
const q=await page()
await q.waitForSelector('text=2 / 8 online')
await q.keyboard.press('e')
await q.waitForSelector('text=Enter car',{timeout:4000})
await q.close()
await p.keyboard.down('w')
await p.waitForSelector('text=Coaching Fees',{timeout:12000})
await p.keyboard.up('w')
console.log('chapter passed')
}finally{await browser.close()}


async (page) => {
 const base='http://127.0.0.1:4175/header-people/source/header.html';
 const out='/Users/jasonmcbride/projects/web/rails/magpie-inventory/design/store/app-store-v4/header-people';
 const checks=[];
 for (const version of [{width:3840,height:1646,query:'',safe:{left:1097,top:493,width:1646,height:661}},{width:5244,height:2950,query:'?size=universal',safe:{left:1921,top:660,width:1402,height:962}}]) {
   await page.setViewportSize({width:version.width,height:version.height});
   await page.goto(base+version.query);
   await page.evaluate(async()=>{await document.fonts.ready;await Promise.all([...document.images].map(x=>x.decode()));});
   checks.push(await page.evaluate(v=>({size:[v.width,v.height],safe:v.safe,elements:[...document.querySelectorAll('.brand img,.descriptor,h1')].map(e=>{const r=e.getBoundingClientRect();return {element:e.className||e.tagName,withinSafeArea:r.left>=v.safe.left&&r.right<=v.safe.left+v.safe.width&&r.top>=v.safe.top&&r.bottom<=v.safe.top+v.safe.height,bounds:{x:r.x,y:r.y,width:r.width,height:r.height}};})}),version));
   const size=version.width+'x'+version.height;
   await page.screenshot({path:out+'/magpie-people-header-'+size+'.png'});
   const zoom=1440/version.width;
   await page.setViewportSize({width:1440,height:Math.ceil(version.height*zoom)});
   await page.evaluate(z=>{document.querySelector('.art').style.zoom=z;document.body.style.overflow='hidden';},zoom);
   await page.screenshot({path:out+'/preview-'+size+'.png'});
   await page.evaluate(()=>document.body.classList.add('guides'));
   await page.screenshot({path:out+'/safe-area-preview-'+size+'.png'});
 }
 console.log(JSON.stringify(checks));
 return checks;
}
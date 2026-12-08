async (page) => {
 const base='http://127.0.0.1:4173/header-people/source/header.html';
 const out='/Users/jasonmcbride/projects/web/rails/magpie-inventory/design/store/app-store-v2/header-people';
 await page.setViewportSize({width:3840,height:1646});
 await page.goto(base);
 await page.evaluate(async()=>{await document.fonts.ready;await Promise.all([...document.images].map(x=>x.decode()));});
 const bounds=await page.evaluate(()=>{
  const safe={left:1097,right:2743,top:493,bottom:1154};
  return [...document.querySelectorAll('.brand img,.descriptor,h1')].map(e=>{const r=e.getBoundingClientRect();return {element:e.className||e.tagName,withinSafeArea:r.left>=safe.left&&r.right<=safe.right&&r.top>=safe.top&&r.bottom<=safe.bottom,bounds:{x:r.x,y:r.y,width:r.width,height:r.height}};});
 });
 await page.screenshot({path:out+'/magpie-people-header-3840x1646.png'});
 await page.setViewportSize({width:1440,height:618});
 await page.evaluate(()=>{document.querySelector('.art').style.zoom='0.375';document.body.style.overflow='hidden';});
 await page.screenshot({path:out+'/preview.png'});
 await page.goto(base+'?guides');
 await page.evaluate(async()=>{document.querySelector('.art').style.zoom='0.375';document.body.style.overflow='hidden';await document.fonts.ready;await Promise.all([...document.images].map(x=>x.decode()));});
 await page.screenshot({path:out+'/safe-area-preview.png'});
 return bounds;
}
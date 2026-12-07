async page => {
  const base = 'http://127.0.0.1:4188/source/gallery.html?device=ipad-landscape';
  const root = '/Users/jasonmcbride/projects/web/rails/magpie-inventory/design/store/app-store-v8';
  await page.setViewportSize({width:2752,height:2064});
  await page.goto(base+'&slide=0');
  const slides = await page.evaluate(()=>window.campaignSlides);
  for (const [i, slide] of slides.entries()) {
    await page.goto(base+'&slide='+i);
    await page.evaluate(async () => {
      document.querySelector('.artboard').style.zoom=2;
      await document.fonts.ready;
      await Promise.all([...document.images].map(img=>img.decode()));
      const image=document.querySelector('.capture img');
      const bounds=image.getBoundingClientRect();
      const copy=document.querySelector('.copy').getBoundingClientRect();
      const touching=copy.left<bounds.right && copy.right>bounds.left && copy.bottom>bounds.top && copy.top<bounds.bottom;
      if(image.naturalWidth!==2752 || image.naturalHeight!==2064 || Math.abs(bounds.width/bounds.height-4/3)>.0001 || bounds.left<0 || bounds.right>2752 || bounds.top<0 || bounds.bottom>2064 || touching) throw Error('Check landscape artwork: '+location.search);
    });
    await page.screenshot({path:root+'/ipad-13-landscape/'+slide.file+'.png'});
  }
}

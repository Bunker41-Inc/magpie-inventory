// Run this function through playwright-cli run-code with the artwork server
// serving design/store/app-store-v3-people at http://127.0.0.1:4173.
async (page) => {
  const destination = '/Users/jasonmcbride/projects/web/rails/magpie-inventory/design/store/app-store-v3-people';
  const base = 'http://127.0.0.1:4174/source/gallery.html';
  await page.goto(base + '?slide=0');
  const slides = await page.evaluate(() => window.campaignSlides);
  const results = [];
  for (const device of ['iphone', 'ipad']) {
    const tablet = device === 'ipad';
    await page.setViewportSize({width: tablet ? 2064 : 1320, height: tablet ? 2752 : 2868});
    for (let i = 0; i < slides.length; i++) {
      await page.goto(base + `?device=${device}&slide=${i}`);
      await page.evaluate(async (zoom) => {
        document.querySelector('.artboard').style.zoom = zoom;
        document.body.style.overflow = 'hidden';
        await document.fonts.ready;
        await Promise.all([...document.images].map(img => img.decode()));
      }, tablet ? '2' : '3');
      const name = `${tablet ? 'ipad-13' : 'iphone-6.9'}/${slides[i].file}.png`;
      await page.screenshot({path: `${destination}/${name}`, animations: 'disabled'});
      results.push(name);
    }
    await page.setViewportSize({width:1500, height:tablet ? 980 : 1440});
    await page.goto(base + `?device=${device}`);
    await page.evaluate(async () => {
      await document.fonts.ready;
      await Promise.all([...document.images].map(img => img.decode()));
    });
    await page.screenshot({path:`${destination}/preview-${device}.png`,fullPage:true,animations:'disabled'});
  }
  console.log(JSON.stringify(results));
}

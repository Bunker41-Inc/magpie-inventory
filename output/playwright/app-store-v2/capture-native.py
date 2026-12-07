import subprocess, time, sys, json
from pathlib import Path
kind = sys.argv[1]
uuid = {'iphone':'DEA4DDE0-B8D1-4B91-9180-AEC1BF585F66','ipad':'EE61067C-F006-4574-9A57-B548A664D8F4'}[kind]
root = Path('/Users/jasonmcbride/projects/web/rails/magpie-inventory/design/store/app-store-v2/source/captures') / kind
routes = [
('01-overview','kestrel-steel/'),
('02-assets','kestrel-steel/items/224808'),
('03-counting','kestrel-steel/counts/74'),
('04-locations','kestrel-steel/locations'),
('05-checkouts','kestrel-steel/checkouts'),
('06-replenishment','kestrel-steel/purchase_orders/reorder'),
('07-purchasing','kestrel-steel/purchase_orders/240'),
('08-jobs','kestrel-steel/jobs/195'),
('09-reports','kestrel-steel/reports/accuracy_trend'),
('10-catalog','kestrel-steel/items?type=equipment'),
('11-serials','kestrel-steel/items/224799/serials/9294/edit'),
('12-sites','kestrel-steel/sites'),
('13-demo-items','demo-hardware-co/items?view=grid'),
('14-demo-count','demo-hardware-co/counts/2')]
def run(*args):
    subprocess.run(args,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
run('xcrun','simctl','status_bar',uuid,'override','--time','9:41','--dataNetwork','wifi','--wifiMode','active','--wifiBars','3','--batteryState','discharging','--batteryLevel','100')
for name,route in routes:
    run('xcrun','simctl','openurl',uuid,'magpie://o/'+route)
    time.sleep(14)
    destination = root/(name+'.png')
    for attempt in range(12):
        run('xcrun','simctl','io',uuid,'screenshot',str(destination))
        # A native loading screen has essentially no variation in its content area.
        crop = '80x145+4+27' if kind == 'iphone' else '80x145+4+27'
        value = subprocess.check_output(['magick',str(destination),'-resize','88x192!','-crop',crop,'-format','%[fx:standard_deviation]','info:'],text=True)
        if float(value) > 0.025: break
        print(kind, name, 'waiting for content', flush=True)
        time.sleep(5)
    else: raise RuntimeError('Screen still loading: '+name)
    print(kind, name, flush=True)
(root/'capture-manifest.json').write_text(json.dumps({'device':kind,'method':'Unmodified Magpie iOS app in iOS Simulator; simctl screenshots','screens':[{'file':n+'.png','route':'/o/'+r} for n,r in routes]},indent=2))

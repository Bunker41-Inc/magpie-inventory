namespace :brand do
  desc "Render icons, favicons, PWA launch images, email/print logos and native app icons from app/assets/images/brand"
  task assets: :environment do
    BrandAssets.generate
  end

  desc "Capture app screens with sample data and render store artwork into design/store (SKIP_CAPTURE=1 reuses the last captures)"
  task store: :environment do
    system("bin/rails", "test", "test/store/capture.rb", exception: true) unless ENV["SKIP_CAPTURE"].present?
    BrandAssets::Store.generate
  end
end

# Dates as people write them: "March 1, 2027", not Rails' "March 01, 2027".
# I18n.l uses the same formats (config/locales/en.yml).
Date::DATE_FORMATS[:long] = "%B %-d, %Y"
Time::DATE_FORMATS[:long] = "%B %-d, %Y %H:%M"

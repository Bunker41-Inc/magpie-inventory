# The founding sponsorship page (ADR-097).
module SponsorsHelper
  # A level's yearly amount, like "$10,000" (Canadian dollars, said beside it).
  def sponsorship_amount(tier) = "$#{number_with_delimiter(tier.amount)}"

  # The level choices on the inquiry form, with each tier's amount.
  def sponsorship_level_options
    Sponsorship::LEVELS.map do |key, name|
      tier = Sponsorship.tier(key)
      [ tier ? "#{name}, #{sponsorship_amount(tier)} #{Sponsorship::CURRENCY} a year" : name, key ]
    end
  end

  # aria-invalid, and aria-describedby pointing at the field's error (field_error) and any hint, for a field on the form.
  def inquiry_aria(inquiry, attribute, hint: nil)
    error = "sponsorship_inquiry_#{attribute}_error" if inquiry.errors[attribute].any?
    { invalid: (true if error), describedby: [ error, hint ].compact.join(" ").presence }
  end
end

module ApplicationHelper
  # Formats integer minor units as money the way es-MX shows it: "$3,299.00"
  # for MXN, "USD 3,299.00" for any other currency, "—" when unknown.
  def format_money(cents, currency = "MXN")
    return "—" if cents.nil?

    currency = currency.presence || "MXN"
    unit = currency == "MXN" ? "$" : "#{currency} "
    number_to_currency(cents / 100.0, unit: unit, delimiter: ",", separator: ".", precision: 2, format: "%u%n", negative_format: "-%u%n")
  end

  # "+$20.00" / "-$20.00" / "$0.00".
  def format_signed_change(cents, currency = "MXN")
    amount = format_money(cents.abs, currency)
    return "+#{amount}" if cents.positive?
    return "-#{amount}" if cents.negative?

    amount
  end

  # "2026-11-25 09:00:00 UTC", or "—" when nil.
  def format_timestamp(time)
    return "—" if time.nil?

    time.utc.strftime("%Y-%m-%d %H:%M:%S UTC")
  end

  # A price drop is good news (accent); a rise is danger; no change is muted.
  def change_class(cents)
    if cents.negative? then "text-accent"
    elsif cents.positive? then "text-danger"
    else "text-ink/70"
    end
  end
end

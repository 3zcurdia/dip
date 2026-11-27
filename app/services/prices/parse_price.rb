class Prices::ParsePrice
  # Contract: "$1,234.56" and "MX$1,234.56" become 123456 cents — strips
  # currency words, symbols and whitespace, removes thousands commas, and
  # requires digits with an optional two-digit decimal fraction. Returns nil
  # when text is nil, blank or unparseable. Raises nothing; idempotent and
  # side-effect free. Shared by add-time and re-check scrapes.
  def self.call(text:)
    digits = text.to_s.gsub(/[[:alpha:]\s$]/, "").delete(",")
    match = digits.match(/\A(\d+)(?:\.(\d{2}))?\z/)
    return nil unless match

    match[1].to_i * 100 + match[2].to_i
  end
end

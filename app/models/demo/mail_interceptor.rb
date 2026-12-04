module Demo
  # Nothing is emailed to the shared demo account (ADR-046). Its address is at example.com, which takes no mail, and
  # bounces count against the sending reputation. That covers notifications and digests, and the password reset,
  # unlock and confirmation emails anyone could ask for by typing its address. Other recipients still get theirs.
  module MailInterceptor
    module_function

    def delivering_email(message)
      addresses = [ *message.to, *message.cc, *message.bcc ].map { |address| address.to_s.downcase }
      demo = User.where(demo: true, email: addresses).pluck(:email)
      return if demo.empty?
      %i[to cc bcc].each do |field|
        kept = Array(message.public_send(field)).reject { |address| demo.include?(address.to_s.downcase) }
        message.public_send(:"#{field}=", kept.presence)
      end
      message.perform_deliveries = false if [ *message.to, *message.cc, *message.bcc ].empty?
    end
  end
end

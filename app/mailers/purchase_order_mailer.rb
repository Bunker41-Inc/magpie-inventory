# A purchase order to its vendor ("Email to vendor", ADR-074): the PDF, to the address on the vendor's record and
# nowhere else, with a copy to whoever sent it. Replies go to them. It's the buyer's email, so like the PDF it doesn't
# carry Magpie's logo; the From name says who it's from and that Magpie sent it.
class PurchaseOrderMailer < ApplicationMailer
  layout false

  def to_vendor
    @po, @sender = params[:purchase_order], params[:sender]
    @organization, @vendor = @po.organization, @po.vendor
    return if @vendor.email.blank?
    attachments["#{@po.reference}.pdf"] = { mime_type: "application/pdf", content: Purchasing::Pdf.render(@po, show_cost: true) }
    from = Mail::Address.new(Brand.mailer_from)
    mail to: @vendor.email, cc: @sender.email, reply_to: email_address_with_name(@sender.email, @sender.name),
         from: email_address_with_name(from.address, "#{@organization.name} via #{Brand.name}"),
         subject: "Purchase order #{@po.reference} from #{@organization.name}"
  end
end

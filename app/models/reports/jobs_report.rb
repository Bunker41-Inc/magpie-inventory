module Reports
  class JobsReport < Base
    report title: "Jobs", description: "Materials used and cost per job.", filters: %i[date_from date_to status job_id], group: "Jobs"

    def columns
      [ Column.new(key: :job, label: "Job"), Column.new(key: :client, label: "Client"), Column.new(key: :status, label: "Status", type: :status),
        Column.new(key: :items_used, label: "Items used", type: :integer), Column.new(key: :tools_out, label: "Tools out", type: :integer),
        Column.new(key: :cost, label: "Materials cost", type: :money, cost: true) ]
    end

    def query
      scope = organization.jobs.order(created_at: :desc)
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(status: filters[:status]) if filters[:status]
      scope = scope.where(id: filters[:job_id]) if filters[:job_id]
      scope
    end

    def row(job)
      { job: "#{job.reference} #{job.name}", client: job.client_name, status: job.status_label, items_used: job.consumption.size,
        tools_out: job.checkouts.open.count, cost: job.total_cost, links: { job: } }
    end

    def self.status_options = Job::STATUSES.invert.to_a
  end
end

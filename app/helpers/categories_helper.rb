module CategoriesHelper
  # The organization's categories as [path, id] by path ("Tools › Power tools"), for a select or a checklist.
  # except: a category left out with the ones inside it (where a category can't move to).
  def category_options(except: nil)
    categories = current_organization.categories.active.to_a
    categories.reject! { |c| c.id == except.id || c.descendant_of?(except) } if except&.persisted?
    Category.path_names(categories).map { |id, path| [ path, id ] }.sort_by { |path, _| path.downcase }
  end
end

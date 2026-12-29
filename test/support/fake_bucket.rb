# Stands in for the R2 client in backup tests: the four calls BackupStore
# makes, two objects per listing page.
class FakeBucket
  Item = Struct.new(:key, :last_modified, :size)
  Page = Struct.new(:contents)
  Body = Struct.new(:body)

  attr_reader :objects, :times, :uploads
  attr_accessor :damage

  def initialize
    @objects = {}
    @times = {}
    @uploads = 0
  end

  def put_object(key:, body:, **)
    @uploads += 1
    @objects[key] = body.dup
    @times[key] = Time.current
  end

  def get_object(key:, **)
    data = @objects.fetch(key)
    Body.new(StringIO.new(damage ? damage.call(data) : data))
  end

  def delete_object(key:, **)
    @objects.delete(key)
  end

  def list_objects_v2(prefix:, **)
    @objects.keys.select { |key| key.start_with?(prefix) }.sort
            .map { |key| Item.new(key, @times[key], @objects[key].bytesize) }
            .each_slice(2).map { |items| Page.new(items) }
  end

  def keys(prefix)
    @objects.keys.select { |key| key.start_with?(prefix) }
  end
end

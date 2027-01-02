# frozen_string_literal: true

# Code holding a ComplexType can hand it to Typedef and take the answer
# back only if the trip there and back keeps the type as it was.
describe Solargraph::ComplexType do
  describe '#to_typedef_typeset' do
    [
      '::Array(::String, ::Integer)',
      '::String, ::Array(::String, ::Integer)',
      '::Array<::Array(::String, ::Integer)>',
      '::Hash{::String => ::Integer}, nil',
      '::Hash{::Symbol => ::String, ::Integer}, nil',
      '::Array<::Hash{::String => ::Integer}>',
      '::Hash<::String, ::Integer>',
      '::Class<>',
      '::Enumerator<::String, ::String, nil>',
      '::Array<::Enumerator<::String, ::String>>',
      '::Hash{::String => ::Enumerator<::String, ::String>}',
      'Foo<Bar, Bar>'
    ].each do |tag|
      it "comes back from Typedef as #{tag}" do
        expect(described_class.parse(tag).to_typedef_typeset.to_complex_type.rooted_tags).to eq(tag)
      end
    end
  end
end

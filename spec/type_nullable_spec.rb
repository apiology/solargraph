# frozen_string_literal: true

# Type#nullable? asks whether a value of the type could be nil; each kind
# of type gives the same answer for the same tag.
describe Solargraph::Type do
  describe '#nullable?' do
    {
      'nil' => true,
      'String' => false,
      'String, nil' => true,
      'self' => false
    }.each do |tag, nullable|
      context "with #{tag}" do
        let(:complex_type) { Solargraph::ComplexType.parse(tag) }

        it 'answers the same as a ComplexType' do
          expect(complex_type.nullable?).to be(nullable)
        end

        it 'answers the same as a Typedef::Typeset' do
          expect(complex_type.to_typedef_typeset.nullable?).to be(nullable)
        end

        next if tag.include?(',')

        it 'answers the same as a ComplexType::UniqueType' do
          expect(complex_type.items.fetch(0).nullable?).to be(nullable)
        end

        it 'answers the same as a Typedef::Concrete' do
          expect(complex_type.to_typedef_typeset.types.fetch(0).nullable?).to be(nullable)
        end
      end
    end

    context 'with self replaced by nil' do
      it 'is nullable as a ComplexType' do
        type = Solargraph::ComplexType.parse('self').self_to_type(Solargraph::ComplexType::NIL)
        expect(type.nullable?).to be(true)
      end

      it 'is nullable as a ComplexType::UniqueType' do
        type = Solargraph::ComplexType.parse('self').items.fetch(0).self_to_type(Solargraph::ComplexType::NIL)
        expect(type.nullable?).to be(true)
      end
    end
  end
end

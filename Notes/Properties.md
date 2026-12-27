### Properties

# CSS

Position:Relative - position with respect to its normal flow
Position:Absolute - position with respect to its positioned Parent

// Height of whole section
const scrollHeight = section.scrollHeight;

// section.clientHeight: what is height of section in viewport
// section.scrollTop: How much section is scrolled from it's(section's) top

// how much section is scrolled (with respect to document)
const scrolledValue = section.clientHeight + section.scrollTop;

# element.scrollLeft

It is used to get or set the number of pixels that an element's content is scrolled horizontally.

# window.scrollX & scrollY

The scrollX property returns the number of pixels that the document is currently scrolled horizontally or vertically

# eventObj.pageX & pageY

The pageX property in represents the horizontal coordinate (in pixels) of MOUSE POINTER relative to the WHOLE DOCUMENT(in entire HTML)

# clientX & clientY

The pageX property in represents the horizontal coordinate (in pixels) of the MOUSE POINTER relative to the VIEWPORT

# mouseleave & mouseout

The mouseout event is triggered when the mouse pointer leaves any descendant element of the target element, even if it is still inside the target element.
The mouseleave event is triggered ONLY WHEN the mouse pointer leaves the target element itself.

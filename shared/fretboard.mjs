// Physical data is never mirrored: index 0 = string 6 E, index 5 = string 1 e.
export const guitarStrings=['E (6)','A (5)','D (4)','G (3)','B (2)','e (1)'];
export function fretboardGeometry(width,height,start=1,count=5,flipped=false){
 const left=16,right=width-16,top=28,bottom=height-36,cell=(right-left)/count;
 return {left,right,top,bottom,cell,
  x:fret=>left+((flipped?fret-start:count-1-(fret-start))+.5)*cell,
  y:index=>top+index*(bottom-top)/5,
  nut:flipped?left:right,
  hit:(x,y)=>{const visual=Math.floor((x-left)/cell),index=Math.round((y-top)/((bottom-top)/5));if(x<left||x>=right||y<top-24||y>bottom+24||index<0||index>5)return null;return{string:6-index,fret:start+(flipped?visual:count-1-visual)};},
 };
}

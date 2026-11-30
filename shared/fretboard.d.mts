export const guitarStrings:string[];
export function fretboardGeometry(width:number,height:number,start?:number,count?:number,flipped?:boolean):{left:number;right:number;top:number;bottom:number;cell:number;nut:number;x(fret:number):number;y(index:number):number;hit(x:number,y:number):{string:number;fret:number}|null};
